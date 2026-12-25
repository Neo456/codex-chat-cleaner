'use strict';

function App() {
  const [chats,setChats]=useState([]);
  const [prefs,setPrefs]=useState(initialPrefs);
  const locale=localeFor(prefs.language);
  const {t,sections,collation,folderName,showBytes,countLabel,titleOf,localize,found,deleted}=locale;
  useLayoutEffect(()=>{document.documentElement.lang=locale.language;},[locale]);
  const [marked,setMarked]=useState(new Set());
  const [current,setCurrent]=useState(null);
  const [panel,setPanel]=useState('');
  const [messages,setMessages]=useState([]);
  const [cursor,setCursor]=useState(null);
  const [query,setQuery]=useState('');
  const [scope,setScope]=useState(initialPrefs.initialScope);
  const [folder,setFolder]=useState('');
  const [sort,setSort]=useState('new');
  const [listing,setListing]=useState(true);
  const [warnings,setWarnings]=useState([]);
  const [listFailed,setListFailed]=useState(false);
  const [busy,setBusy]=useState('');
  const [done,setDone]=useState(0);
  const [reading,setReading]=useState(false);
  const [failure,setFailure]=useState('');
  const [olderBusy,setOlderBusy]=useState(false);
  const [snapshotAvailable,setSnapshotAvailable]=useState(false);
  const [notice,setNotice]=useState(null);
  const [version,setVersion]=useState('');
  const [activeId,setActiveId]=useState(null);
  const scroll=useRef(null), scrollDestination=useRef(null);
  const request=useRef(0), loadingList=useRef(false), action=useRef('');
  const listApi=useRef(null), savedTop=useRef(0), returnFocus=useRef(null);
  const settingsRequest=useRef(0);
  const onList=!current&&!panel;
  const locked=listing||!!busy||listFailed;
  const activeChat=current?.kind==='local'?current.chat:null;
  const indexed=useMemo(()=>chats.map(chat=>({chat,needle:chatNeedle(chat)})),[chats]);
  const folders=useMemo(()=>[...new Set(chats.map(item=>item.folder))].sort((a,b)=>
    collation.compare(folderName(a),folderName(b))||collation.compare(a,b)),[chats,collation,folderName]);
  const totals=useMemo(()=>{
    const archive=chats.reduce((n,c)=>n+Number(c.archived),0);
    const protectedCount=chats.reduce((n,c)=>n+Number(!!c.protectedReason),0);
    return {all:chats.length,active:chats.length-archive,archive,protected:protectedCount};
  },[chats]);
  const visible=useMemo(()=>{
    const term=normalize(query);
    return indexed.filter(({chat,needle})=>
      (!term||needle.includes(term)) && (scope==='all'||(scope==='protected'?!!chat.protectedReason:(scope==='archive')===chat.archived))
      && (!folder||folder===(chat.folder||noFolder))).map(item=>item.chat).sort((a,b)=>{
        if(sort==='name') return collation.compare(titleOf(a),titleOf(b));
        if(sort==='size') return b.bytes-a.bytes;
        return (b.updated-a.updated)*(sort==='old'?-1:1);
      });
  },[indexed,query,scope,folder,sort,collation,titleOf]);
  const eligible=useMemo(()=>visible.filter(chat=>!chat.protectedReason),[visible]);
  const selected=useMemo(()=>eligible.filter(chat=>marked.has(chat.id)),[eligible,marked]);
  const bytes=useMemo(()=>visible.reduce((sum,c)=>sum+c.bytes,0),[visible]);
  const position=Math.max(0,visible.findIndex(chat=>chat.id===activeId));
  const result=visible[position];
  const readerIndex=activeChat?visible.findIndex(chat=>chat.id===activeChat.id):-1;
  const dismiss=useCallback(()=>setNotice(null),[]);
  function report(error){setNotice({error:true,text:error?.message || String(error)});}
  useLayoutEffect(()=>{
    const dark=window.matchMedia('(prefers-color-scheme: dark)');
    const apply=()=>{document.documentElement.dataset.palette=prefs.theme==='system'?(dark.matches?'dark':'light'):prefs.theme;};
    apply();
    dark.addEventListener('change',apply);
    return ()=>dark.removeEventListener('change',apply);
  },[prefs.theme]);

  async function changePrefs(patch) {
    const next={...prefs,...patch};
    if(next.language!==prefs.language) dismiss();
    const token=++settingsRequest.current;
    setPrefs(next);
    try {
      await bridge('preferences',{settings:next});
    } catch(error) {
      if(token===settingsRequest.current){setPrefs(prefs);report(error);}
    }
  }

  useLayoutEffect(()=>{
    // A hidden, changed or protected chat is never part of a future batch.
    const available=new Set(eligible.map(item=>item.id));
    setMarked(previous=>{
      const next=new Set([...previous].filter(id=>available.has(id)));
      return next.size===previous.size?previous:next;
    });
  },[eligible]);

  useLayoutEffect(()=>{
    if(!scroll.current||scrollDestination.current===null) return;
    const dest=scrollDestination.current;
    scroll.current.scrollTop=dest==='bottom'?scroll.current.scrollHeight
      : dest==='top'?0:dest.top+scroll.current.scrollHeight-dest.height;
    scrollDestination.current=null;
  },[messages,reading,current]);

  useLayoutEffect(()=>{
    savedTop.current=0;
    listApi.current?.restore(0);
    setActiveId(null);
  },[query,folder,scope,sort]);

  function leaveReader(){
    ++request.current;
    scrollDestination.current=null;
    setCurrent(null);setMessages([]);setCursor(null);
    setReading(false);setFailure('');setOlderBusy(false);
  }
  function rememberList() {
    if(onList) savedTop.current=listApi.current?.capture()||0;
  }
  function back(focus='list'){
    if(action.current) return;
    returnFocus.current=focus;
    leaveReader();
    setPanel('');setNotice(null);
  }
  function navigate(section) {
    if(action.current||!Object.hasOwn(sections,section)) return;
    if(scopes.includes(section)||section==='protected'){
      if(!onList) back(section===scope?'preserve':'top');
      if(section!==scope && !listFailed) setNotice(null);
      setScope(section);
    }else{
      rememberList();
      leaveReader();
      setPanel(section);setNotice(null);
    }
  }
  function focusSearch(){
    if(action.current) return;
    if(!onList) back('search');
    else {const input=document.getElementById('chat-search');input?.focus();input?.select();}
  }
  useLayoutEffect(()=>{
    if(current){document.querySelector('.reader .back')?.focus({preventScroll:true});return;}
    if(panel){document.querySelector('.auxiliary h1')?.focus({preventScroll:true});return;}
    const focus=returnFocus.current;
    if(!focus) return;
    returnFocus.current=null;
    listApi.current?.restore(focus==='top'?0:savedTop.current);
    if(focus==='search') focusSearch();
    else if(focus==='list'&&result) listApi.current?.move(position);
    else document.querySelector('.library h1')?.focus({preventScroll:true});
  },[current,panel]);

  async function openChat(chat){
    if(action.current) return;
    const token=++request.current;
    setNotice(null);setPanel('');
    setCurrent({kind:'local',chat});
    setActiveId(chat.id);setMessages([]);setCursor(null);
    setOlderBusy(false);setReading(true);setFailure('');
    scrollDestination.current=null;
    try{
      const data=await bridge('history',{id:chat.id});
      if(token!==request.current) return;
      scrollDestination.current='bottom';
      setMessages(data.messages);setCursor(data.cursor||null);
    }catch(error){
      if(token===request.current) setFailure(error.message||String(error));
    }finally{
      if(token===request.current) setReading(false);
    }
  }
  const openRow=useCallback(chat=>{
    if(action.current||loadingList.current) return;
    savedTop.current=listApi.current?.capture()||0;
    void openChat(chat);
  },[]);
  function step(delta){
    if(action.current||readerIndex<0||loadingList.current) return;
    const chat=visible[readerIndex+delta];
    if(chat) void openChat(chat);
  }

  function acceptList(data){
    const changed=new Set(data.changedIDs||[]);
    setVersion(data.version||'');
    setListFailed(false);setWarnings(data.warnings||[]);
    setChats(data.chats);
    setSnapshotAvailable(!!data.snapshotAvailable);
    setFolder(previous=>previous&&!data.chats.some(chat=>(chat.folder||noFolder)===previous)?'':previous);
    if(changed.size){
      setMarked(previous=>new Set([...previous].filter(id=>!changed.has(id))));
    }
  }
  async function reload(){
    if(action.current||loadingList.current) return;
    loadingList.current=true;
    const token=request.current;
    setListing(true);setNotice(null);
    try{
      const data=await bridge('list');
      acceptList(data);
      if(activeChat && token===request.current){
        const same=data.chats.find(chat=>chat.id===activeChat.id);
        if(same) await openChat(same);
        else {back('preserve');setNotice({error:true,textKey:'noLongerLocal'});}
      } else if(data.changedIDs?.some(id=>marked.has(id))){
        // A refresh can finish after the user switches the language.
        setNotice({textKey:'changed'});
      }
    }catch(error){
      setListFailed(true);setMarked(new Set());report(error);
    }finally{
      loadingList.current=false;setListing(false);
    }
  }
  async function openSnapshot(method){
    if(action.current) return;
    rememberList();
    action.current='open';setBusy('open');
    try{
      const snapshot=await bridge(method);
      if(snapshot.cancelled) return;
      leaveReader();setPanel('');setNotice(null);
      scrollDestination.current='top';
      setCurrent({kind:'snapshot',title:snapshot.title,original:snapshot.originalURL});
      setMessages(snapshot.messages);
    }catch(error){report(error);}
    finally{action.current='';setBusy('');}
  }
  async function older(){
    if(!cursor||olderBusy||!activeChat||loadingList.current) return;
    const token=request.current;
    setOlderBusy(true);setNotice(null);
    try{
      const data=await bridge('history',{id:activeChat.id,cursor});
      if(token!==request.current||!scroll.current) return;
      scrollDestination.current={top:scroll.current.scrollTop,height:scroll.current.scrollHeight};
      setMessages(previous=>[...data.messages,...previous]);
      setCursor(data.cursor||null);
    }catch(error){
      if(token===request.current) report(error);
    }finally{
      if(token===request.current) setOlderBusy(false);
    }
  }
  async function reveal(){
    if(!activeChat||action.current) return;
    const token=request.current;
    try{await bridge('reveal',{id:activeChat.id});}
    catch(error){if(token===request.current) report(error);}
  }
  async function original(){
    const token=request.current;
    try{await bridge('openOriginal',activeChat?{id:activeChat.id}:{});}
    catch(error){if(token===request.current) report(error);}
  }
  const mark=useCallback((id,enabled)=>{
    if(action.current||loadingList.current) return;
    setMarked(previous=>{
      const next=new Set(previous);
      if(enabled) next.add(id); else next.delete(id);
      return next;
    });
  },[]);
  function clear(){setMarked(new Set());}

  async function remove(){
    if(!selected.length||action.current||loadingList.current||listFailed||!onList) return;
    const ids=selected.map(item=>item.id);
    action.current='delete';setDone(0);setBusy('delete');setNotice(null);
    try{
      const response=await bridge('delete',{ids});
      if(response.cancelled) return;
      const removed=new Set(response.removed);
      const detail=Object.entries(response.errors).map(([id,reason])=>
        (selected.find(chat=>chat.id===id)?.title||t.untitled)+' — '+localize(reason));
      if(response.cacheWarning) detail.push(t.cacheWarning);
      setMarked(new Set(ids.filter(id=>!removed.has(id))));
      setChats(previous=>previous.filter(c=>!removed.has(c.id)));
      // Codex can remove related sessions or return an error after a partial change.
      // Re-scan before re-enabling selection, including after a timeout.
      try{acceptList(await bridge('list'));}
      catch(error){
        setListFailed(true);clear();
        detail.push(t.refreshFailed);
      }
      setNotice({text:deleted(removed.size,ids.length),error:!!detail.length,detail});
    }catch(error){report(error);}
    finally{action.current='';setBusy('');}
  }

  useEffect(()=>{void reload();},[]);
  useLayoutEffect(()=>{
    const onChoose=()=>{void openSnapshot('pickSnapshot');};
    const onRefresh=()=>{void reload();};
    const onNavigate=event=>navigate(event.detail);
    const onProgress=event=>setDone(Number(event.detail)||0);
    const onKey=event=>{
      if(event.defaultPrevented||event.isComposing||event.keyCode===229||action.current) return;
      const key=event.key;
      if(event.metaKey && !event.altKey && !event.ctrlKey && !event.shiftKey){
        if(event.code==='KeyF'||key.toLowerCase()==='f'){event.preventDefault();focusSearch();}
        else if(event.code==='KeyR'){event.preventDefault();void reload();}
        else if(event.code==='KeyO'){event.preventDefault();onChoose();}
        else if(event.code==='Comma'){event.preventDefault();navigate('settings');}
        else if(event.code==='Slash'){event.preventDefault();navigate('shortcuts');}
        else if(['1','2','3'].includes(key)){event.preventDefault();navigate(scopes[Number(key)-1]);}
        return;
      }
      if(event.metaKey||event.ctrlKey||event.altKey||event.shiftKey) return;
      const target=event.target;
      if(target?.tagName==='SELECT' && !(panel && key==='Escape')) return;
      if(panel){
        if(key==='Escape'){event.preventDefault();back('preserve');}
        return;
      }
      if(current){
        if(key==='Escape'){event.preventDefault();back(current.kind==='snapshot'?'preserve':'list');return;}
        if(window.getSelection()?.isCollapsed===false) return;
        if(key==='ArrowLeft'||key==='ArrowRight'){event.preventDefault();step(key==='ArrowLeft'?-1:1);}
        if(['ArrowUp','ArrowDown','PageUp','PageDown'].includes(key)&&scroll.current){
          event.preventDefault();
          scroll.current.scrollTop+=(key.endsWith('Down')?1:-1)*(key.startsWith('Page')?0.85*scroll.current.clientHeight:60);
        }
        return;
      }
      const searching=target?.id==='chat-search';
      if(key==='Escape'){
        if(searching&&query) setQuery('');
        else if(marked.size) clear();
        else if(searching) target.blur();
        else if(notice) dismiss();
        return;
      }
      if(!result || listing) return;
      const neutral=target===document.body||target===window||target?.tagName==='H1';
      const onRow=neutral||target?.classList?.contains('chat-button');
      const outside=!listApi.current?.isVisible(position);
      const rowControl=target?.closest?.('.row');
      if(['ArrowUp','ArrowDown','Home','End'].includes(key) && (searching||onRow||rowControl)){
        if(searching&&(key==='Home'||key==='End')) return;
        event.preventDefault();
        const index=key==='Home'?0:key==='End'?visible.length-1:searching?(key==='ArrowDown'?0:visible.length-1)
          :outside||neutral?listApi.current?.firstVisible()??0:position+(key==='ArrowDown'?1:-1);
        listApi.current?.move(Math.max(0,Math.min(visible.length-1,index)));
      }else if(key==='Enter'&&(searching||onRow)){
        event.preventDefault();
        if(!searching&&outside){listApi.current?.move(listApi.current.firstVisible());return;}
        if(!event.repeat) openRow(result);
      }else if(key===' '&&onRow){
        event.preventDefault();
        if(outside){listApi.current?.move(listApi.current.firstVisible());return;}
        if(!event.repeat&&!locked&&!result.protectedReason) mark(result.id,!marked.has(result.id));
      }
    };
    const listeners={'keydown':onKey,'refresh-chats':onRefresh,'find-chat':focusSearch,
      'choose-snapshot':onChoose,'navigate':onNavigate,'delete-progress':onProgress};
    for(const [name,fn] of Object.entries(listeners)) window.addEventListener(name,fn);
    return ()=>{for(const [name,fn] of Object.entries(listeners)) window.removeEventListener(name,fn);};
  });

  function reset(){setFolder('');setQuery('');setScope('all');}
  const filtered=!!(query||folder);
  const counts=listing&&!chats.length||listFailed?null:totals;
  const status=listing?t.refreshing:listFailed?t.stale:
    (filtered?found(visible.length,totals[scope]):countLabel(visible.length))+
      (bytes&&prefs.showSizes?' · '+showBytes(bytes):'');
  const noticeView=h(Notice,{notice,onClose:dismiss});
  let empty;
  if(!visible.length){
    empty=listing?h(Empty,{icon:'reload',title:t.loadingList,loading:true}):
      listFailed?h(Empty,{icon:'warning',title:t.unavailable,action:t.retry,onAction:reload}):
      filtered?h(Empty,{icon:'search',title:t.noResults,description:t.tryOther,
        action:t.resetFilters,onAction:()=>{setFolder('');setQuery('');focusSearch();}}):
      scope!=='all'?h(Empty,{icon:scope==='archive'?'archive':'chat',
        title:scope==='archive'?t.noArchive:scope==='protected'?t.noProtected:t.noActive,action:t.all,onAction:reset}):
      h(Empty,{icon:'chat',title:t.emptyLibrary,description:localize(warnings[0])||t.openJSON,
        action:t.file,onAction:()=>openSnapshot('pickSnapshot')});
  }
  return h(LocaleContext.Provider,{value:locale},h('div',{className:'window'},
    h(Sidebar,{scope,panel,onNavigate:navigate,counts,disabled:!!busy,onOpen:openSnapshot,
      snapshotAvailable,hasWarnings:warnings.length>0,imported:current?.kind==='snapshot'}),
    h('main',{className:'pane library',hidden:!onList,'aria-label':t.localChats},
      h(PaneTitle,{detail:status,live:true},sections[scope]),
      h(SearchControls,{query,onQuery:setQuery,folder,onFolder:setFolder,sort,onSort:setSort,folders,disabled:!!busy,listing,refresh:reload}),
      onList&&noticeView,
      h(ChatList,{ref:listApi,visible,sort,prefs,active:position,marked,onFocus:setActiveId,empty,listing,
        scope,onOpen:openRow,onCheck:mark,disabled:!!busy||listing,locked}),
      scope==='protected' ? h('footer',{className:'batch protected-bar'},
        h('span',{className:'status'},glyph('lock',15),t.protectedHint),
        h('button',{className:'link',onClick:()=>navigate('about')},t.details))
        : h(BatchControls,{eligible,selected,disabled:locked,onDelete:remove,busy,onClear:clear,done,
        onAll:enabled=>setMarked(new Set(enabled?eligible.map(c=>c.id):[]))})),
    panel&&h(AuxiliaryPane,{panel,prefs,onChange:changePrefs,noticeView,back,warnings,version,refresh:reload,
      listing,counts,bytes:chats.reduce((n,chat)=>n+chat.bytes,0),onOpen:openSnapshot}),
    current&&h(Reader,{current,reading,messages,cursor,olderBusy,older,marked,locked,mark,readerIndex,count:visible.length,
      onStep:step,onOriginal:original,onReveal:reveal,onBack:()=>back(activeChat?'list':'preserve'),scroller:scroll,noticeView,failure,
      retry:reload,refreshing:listing})));
}

ReactDOM.createRoot(document.getElementById('root')).render(h(App));
