'use strict';

const noFolder = '(none)';
const dayStart = date => new Date(date.getFullYear(),date.getMonth(),date.getDate()).getTime();
const relativeDay = (today, offset) => {
  const d = new Date(today);
  d.setDate(d.getDate()+offset);
  return d.getTime();
};
function useToday() {
  const [day,setDay]=useState(()=>dayStart(new Date()));
  useEffect(()=>{
    const update=()=>setDay(dayStart(new Date()));
    const next=setTimeout(update,Math.max(100,relativeDay(day,1)-Date.now()+100));
    window.addEventListener('focus',update);
    return ()=>{clearTimeout(next);window.removeEventListener('focus',update);};
  },[day]);
  return day;
}
function groupFor(chat,sort,day,{t,monthName}) {
  if(sort==='name') return t.byTitle;
  if(sort==='size') return chat.bytes>=10*1048576?t.largestGroup:chat.bytes>=1048576?t.mediumGroup:t.smallGroup;
  if(!validTime(chat.updated)) return t.unknownDate;
  const date = new Date(chat.updated*1000);
  const localDay = dayStart(date);
  if(localDay===day) return t.today;
  if(localDay===relativeDay(day,-1)) return t.yesterday;
  if(localDay<day && localDay>=relativeDay(day,-6)) return t.recent;
  const month=monthName.format(date).replace(/\sг\.$/,'');
  return month.charAt(0).toUpperCase()+month.slice(1);
}
function rowDate(timestamp,day,{t,timeOnly,dayOnly,localeDate}) {
  if(!validTime(timestamp)) return t.unknownDate;
  const date=new Date(timestamp*1000);
  const start=dayStart(date);
  if(start===day) return timeOnly.format(date);
  return date.getFullYear()===new Date(day).getFullYear()?dayOnly.format(date):localeDate.format(date);
}

function SearchControls({query,onQuery,folder,onFolder,sort,onSort,folders,disabled,listing,refresh}) {
  const {t,sortOptions,folderName}=useLocale();
  const folderOptions = useMemo(()=>{
    const counts = new Map();
    for(const path of folders) counts.set(folderName(path),(counts.get(folderName(path))||0)+1);
    return [['',t.allFolders],...folders.map(path=>[path||noFolder,counts.get(folderName(path))>1 ? path||t.noFolder : folderName(path)])];
  },[folders,folderName,t]);
  return h('div',{className:'command-bar',role:'search','aria-label':t.searchFilters},
    h('div',{className:'search-wrap'},
      h('label',{htmlFor:'chat-search'},glyph('search',17),h('span',{className:'sr-only'},t.search)),
      h('input',{id:'chat-search',className:'search',type:'text',value:query,spellCheck:false,autoComplete:'off',disabled,
        'aria-label':t.searchLabel,placeholder:t.search,onChange:e=>onQuery(e.target.value)}),
      query ? iconButton('close',t.clearSearch,()=>{onQuery('');document.getElementById('chat-search')?.focus();},disabled,'clear',14)
        : h('kbd',{className:'search-key','aria-hidden':true},'⌘F')),
    h('div',{className:'controls'},
      h(Choice,{icon:'folder',label:t.folderFilter,value:folder,onChange:onFolder,options:folderOptions,disabled,
        title:folder===noFolder?t.noFolder:folder,extra:folder?'chosen':''}),
      h(Choice,{icon:'sort',label:t.sortFilter,value:sort,onChange:onSort,disabled,options:sortOptions}),
      iconButton('reload',t.refreshTip,refresh,listing||disabled,listing?'refresh spin':'refresh')));
}

const ChatRow = React.memo(function ChatRow({chat,index,positioned,focused,checked,onOpen,onCheck,onFocus,
    disabled,locked,prefs,day,scope,total,sort}) {
  const locale=useLocale();
  const {t,folderName,timeOnly,localeTime,showBytes,markLabel,openLabel,localize,titleOf}=locale;
  const title=titleOf(chat);
  const reason=localize(chat.protectedReason);
  const {start,end,y,height} = positioned;
  const archived=chat.archived && scope!=='archive';
  const isYesterday=validTime(chat.updated)&&dayStart(new Date(chat.updated*1000))===relativeDay(day,-1);
  const when=isYesterday ? (sort==='old'||sort==='new'?timeOnly.format(chat.updated*1000):t.yesterday) : rowDate(chat.updated,day,locale);
  const folder=folderName(chat.folder);
  const subtitle=[archived?t.archived:'',prefs.showFolders?folder:'',formatTime(chat.updated,localeTime),
    prefs.showSizes?showBytes(chat.bytes):'',reason].filter(Boolean).join(', ');
  return h('div',{role:'listitem','aria-posinset':index+1,'aria-setsize':total,
      className:classList('row',focused&&'focused',checked&&'checked',start&&'first',end&&'last'),
      style:{height,top:y},'data-id':chat.id,'data-row':index},
    reason ?
      h('span',{className:'check-slot locked',title:reason},glyph('lock',15)) :
      h('label',{className:'check-slot',title:checked?t.unmark:t.mark},
        h('input',{type:'checkbox',className:'checkbox',checked,disabled:locked,tabIndex:focused?0:-1,
          'aria-label':markLabel(title),onFocus:()=>onFocus(chat.id),onChange:e=>onCheck(chat.id,e.target.checked)})),
    h('button',{className:'chat-button',disabled,tabIndex:focused?0:-1,
        title:title+(chat.preview && chat.preview!==title?'\n'+chat.preview:''),
        onClick:()=>onOpen(chat),onFocus:()=>onFocus(chat.id),'aria-label':openLabel(title)+'. '+subtitle},
      h('span',{className:'row-content'},
        h('span',{className:'row-title'},
          h('span',{className:'chat-name truncate'},title),
          archived && h('span',{className:'archive-tag'},t.archived)),
        prefs.showFolders && h('span',{className:'chat-folder',title:chat.folder||folder},
          glyph('folder',13),h('span',{className:'truncate'},folder))),
      h('time',{title:formatTime(chat.updated,localeTime)},when),
      prefs.showSizes && h('span',{className:'file-size'},showBytes(chat.bytes)),
      glyph('right',14,'row-open')));
});

// A fixed layout per row density makes both arrow navigation and scroll restoration
// independent of whether the target row is currently mounted.
function organize(items,sort,prefs,day,locale) {
  const height=prefs.compact?40:prefs.showFolders?55:46;
  const rows=[], elements=[];
  let y=0, previous=null;
  items.forEach((chat,index)=>{
    const label=groupFor(chat,sort,day,locale);
    const start=label!==previous;
    if(start){
      if(rows.length) rows.at(-1).end=true;
      const heading=previous===null ? 42 : prefs.compact?42:50;
      elements.push({label,y,height:heading,key:'title-'+index});
      y+=heading;
      previous=label;
    }
    const row={key:chat.id,index,y,height,start,end:index===items.length-1,element:elements.length};
    rows.push(row);
    elements.push(row);
    y+=height;
  });
  return {rows,elements,height:y+12};
}
function atOffset(elements,offset) {
  let a=0,b=elements.length;
  while(a<b){
    const i=(a+b)>>1;
    if(elements[i].y+elements[i].height<=offset) a=i+1;
    else b=i;
  }
  return a;
}
const ChatList=React.forwardRef(function ChatList({visible,sort,prefs,active,marked,onFocus,empty,listing,...props},api){
  const locale=useLocale(), {t}=locale;
  const scroll=useRef(null);
  const pending=useRef(null);
  const [viewport,setViewport]=useState({top:0,height:640});
  const day=useToday();
  const layout=useMemo(()=>organize(visible,sort,prefs,day,locale),[visible,sort,prefs.compact,prefs.showFolders,day,locale]);
  const measure=useCallback(()=>{
    const node=scroll.current;
    if(!node || !node.clientHeight) return;
    const top=Math.max(0,Math.floor(node.scrollTop/128)*128),height=node.clientHeight;
    setViewport(last=>top===last.top && height===last.height?last:{top,height});
  },[]);
  useLayoutEffect(()=>{
    const node=scroll.current;
    if(!node || !window.ResizeObserver) return;
    const observer=new ResizeObserver(measure);
    observer.observe(node);
    measure();
    return ()=>observer.disconnect();
  },[measure]);
  const focusRow=index=>{
    const button=scroll.current?.querySelector('[data-row="'+index+'"] .chat-button');
    if(button) {button.focus({preventScroll:true});pending.current=null;}
  };
  React.useImperativeHandle(api,()=>({
    capture(){
      const y=scroll.current?.scrollTop||0;
      const i=atOffset(layout.elements,y);
      const item=layout.elements[i];
      const row=item?.label?layout.elements[i+1]:item;
      return {y,key:row?.key,offset:(row?.y||0)-y};
    },
    restore(snapshot){
      if(!scroll.current) return;
      const row=snapshot?.key&&layout.rows.find(r=>r.key===snapshot.key);
      const y=row ? row.y-Math.max(1-row.height,snapshot.offset) : (snapshot?.y??snapshot??0);
      scroll.current.scrollTop=y;
      measure();
    },
    firstVisible(){
      const top=scroll.current?.scrollTop||0;
      const i=atOffset(layout.elements,top);
      for(let j=i;j<layout.elements.length;j++){
        const row=layout.elements[j];
        if(!row.label&&row.y>=top) return row.index;
      }
      return Math.max(0,visible.length-1);
    },
    isVisible(index){
      const node=scroll.current,row=layout.rows[index];
      return !!row&&!!node&&row.y+row.height>node.scrollTop&&row.y<node.scrollTop+node.clientHeight;
    },
    move(index,focus=true){
      const row=layout.rows[index], node=scroll.current;
      if(!row||!node) return;
      if(row.y<node.scrollTop) node.scrollTop=row.y;
      else if(row.y+row.height>node.scrollTop+node.clientHeight) node.scrollTop=row.y+row.height-node.clientHeight;
      measure();
      onFocus(visible[index].id);
      if(focus){pending.current=index;focusRow(index);}
    }
  }));
  useLayoutEffect(()=>{
    if(pending.current!==null) focusRow(pending.current);
  });
  // Keep the roving tab stop reachable while off-screen. Selection is based
  // on the whole filtered set and never on the mounted DOM nodes.
  const {elements}=layout;
  const first=atOffset(elements,viewport.top-280);
  const last=atOffset(elements,viewport.top+viewport.height+408);
  const shown=elements.slice(first,last+1);
  const focused=layout.rows[active];
  if(focused?.element<first) shown.unshift(focused);
  if(focused?.element>last) shown.push(focused);
  return h('div',{ref:scroll,className:'list',onScroll:measure,'aria-busy':listing},
    !visible.length ? empty :
      h('div',{className:classList('list-inside',prefs.compact&&'compact',!prefs.showFolders&&'no-folders',
          !prefs.showSizes&&'no-sizes'),role:'list','aria-label':t.chatList,style:{height:layout.height}},
        shown.map(item=>item.label ? h('h2',{key:item.key,className:'group-title',style:{top:item.y,height:item.height}},item.label)
          : h(ChatRow,{key:item.key,chat:visible[item.index],index:item.index,positioned:item,prefs,sort,
              focused:item.index===active,checked:marked.has(item.key),onFocus,day,total:visible.length,...props}))));
});

function BatchControls({eligible,selected,onAll,onClear,onDelete,busy,disabled,done}) {
  const {t,showBytes,selectAllLabel,processed,selectedLabel}=useLocale();
  const box=useRef(null), n=selected.length;
  const all=n>0 && n===eligible.length;
  const total=selected.reduce((sum,c)=>sum+c.bytes,0);
  useLayoutEffect(()=>{box.current.indeterminate=!!n&&!all;},[n,all]);
  const label=all?t.deselect:t.selectAll;
  const deleting=busy==='delete';
  return h('footer',{className:'batch'},
    h('label',{className:classList('select-all',(!eligible.length||disabled)&&'disabled'),
        title:all?t.clearAll:t.allTip},
      h('input',{ref:box,className:'checkbox',type:'checkbox',checked:all,
        'aria-label':all?t.deselect:selectAllLabel(eligible.length),
        disabled:disabled||!eligible.length,onChange:e=>onAll(e.target.checked)}),
      h('span',null,label)),
    !all && n>0 && h('button',{className:'link reset',onClick:onClear,disabled},t.deselect),
    h('div',{className:'selection','aria-live':'polite','aria-atomic':true},
      n ? (deleting && n>1 ? processed(done,n) : selectedLabel(n)+' · '+showBytes(total)) : ''),
    h('button',{className:'danger',disabled:disabled||!n,onClick:onDelete},
      glyph(deleting?'reload':'trash',16,deleting?'spin':''),deleting?t.deleting:t.delete));
}
