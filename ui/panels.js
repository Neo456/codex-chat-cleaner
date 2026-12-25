'use strict';

const tileShapes = {
  all:'M10 2.8c-5.3 0-9 3.2-9 7.3 0 2.1 1 4 2.9 5.4l-.65 3.1a.6.6 0 0 0 .86.65l4.38-2C14 17.9 19 14.5 19 10.1c0-4.1-3.7-7.3-9-7.3Zm10.35 6.4c1.7 1.14 2.65 2.85 2.65 4.65 0 1.83-.88 3.5-2.7 4.7l.48 2.36a.55.55 0 0 1-.8.6l-3.59-1.6c-2.25.38-4.35-.1-5.9-1.06 6.21-.26 10.81-4.52 9.86-9.65Z',
  active:'M12 1a11 11 0 1 0 0 22 11 11 0 1 0 0-22Zm-1.1 5a1.1 1.1 0 1 1 2.2 0v5.35l3.94 2.4a1.1 1.1 0 1 1-1.12 1.9l-4.5-2.75a1.1 1.1 0 0 1-.52-.93Z',
  archive:'M2.4 3h19.2A1.4 1.4 0 0 1 23 4.4v2.4A1.2 1.2 0 0 1 21.8 8H2.2A1.2 1.2 0 0 1 1 6.8V4.4A1.4 1.4 0 0 1 2.4 3Zm.4 6.45h18.4V19a2 2 0 0 1-2 2H4.8a2 2 0 0 1-2-2ZM9 12a1 1 0 1 0 0 2h6a1 1 0 1 0 0-2Z',
  file:'M1.5 8.5v-3a2 2 0 0 1 2-2H9l2.8 2.6h8.7a2 2 0 0 1 2 2v.4ZM1.5 10h21v8.5a2 2 0 0 1-2 2h-17a2 2 0 0 1-2-2Z',
  settings:icons.gear,
  about:'M12 1a11 11 0 1 0 0 22 11 11 0 1 0 0-22Zm0 4a1.5 1.5 0 1 1 0 3 1.5 1.5 0 1 1 0-3Zm-1.25 6a1.25 1.25 0 0 1 2.5 0v6a1.25 1.25 0 0 1-2.5 0Z'
};
function Tile({name}) {
  const shape=tileShapes[name];
  return h('span',{className:'tile tile-'+name,'aria-hidden':true},
    shape ? h('svg',{width:17,height:17,viewBox:'0 0 24 24',fill:'currentColor',focusable:'false'},
      h('path',{d:shape,fillRule:'evenodd'})) : glyph(name==='shortcuts'?'command':name==='protected'?'lock':'pages',name==='protected'?16:18));
}

function Sidebar({scope,panel,onNavigate,counts,disabled,onOpen,snapshotAvailable,hasWarnings,imported}) {
  const {t,sections,number}=useLocale();
  const entry=(id,label,action,count,title)=>{
    const current=(panel || (imported ? 'file' : scope))===id;
    return h('button',{key:id,className:'nav-item',disabled,onClick:action||(()=>onNavigate(id)),
      'data-section':id,'aria-current':current?'page':undefined,title},
      h(Tile,{name:id}),h('span',{className:'nav-text'},label || sections[id]),
      typeof count==='number' && h('span',{className:'nav-count'},number(count)),
      id==='about' && hasWarnings && !counts?.protected && h('span',{className:'warning-mark',title:t.warning},
        glyph('warning',15),h('span',{className:'sr-only'},t.warning)));
  };
  return h('aside',{className:'sidebar'},
    h('div',{className:'brand'},imageMark(38),
      h('div',null,h('strong',null,'Codex Chat Cleaner'),h('span',null,t.onMac))),
    h('nav',{'aria-label':t.sections,className:'side-nav'},
      h('div',{className:'nav-group'},scopes.map((id,i)=>entry(id,null,null,counts?.[id],sections[id]+' (⌘'+(i+1)+')'))),
      h('div',{className:'nav-group extras'},
        entry('file',t.file,()=>onOpen('pickSnapshot'),null,t.fileTip),
        snapshotAvailable && entry('saved',t.saved,()=>onOpen('snapshot')),
        entry('shortcuts',null,null,null,t.shortcutsTip),
        entry('settings',null,null,null,t.settingsTip)),
      h('div',{className:'nav-bottom'},
        (counts?.protected>0 || scope==='protected') && entry('protected',null,null,counts?.protected,t.protectedTip),
        entry('about'))));
}

function Section({title,children,note,extra=''}) {
  return h('section',{className:'section '+extra},h('h2',null,title),
    h('div',{className:'settings-group'},children),note && h('p',{className:'section-note'},note));
}
function Setting({label,control,help}) {
  return h('div',{className:'setting'},
    h('div',{className:'setting-title'},label,help && h('p',null,help)),control);
}
function Settings({prefs,onChange}) {
  const {t,sections}=useLocale();
  const toggle=(key,label,help)=>h('label',{className:'setting toggle-row'},
    h('span',{className:'setting-title'},label, help && h('span',{className:'setting-help'},help)),
    h('input',{className:'switch',type:'checkbox',role:'switch',checked:prefs[key],'aria-label':label,
      onChange:e=>onChange({[key]:e.target.checked})}));
  const menu=(key,label,options)=>h(Setting,{label,control:h(Choice,{label,value:prefs[key],options,setting:key,
    onChange:value=>onChange({[key]:value})})});
  return h(React.Fragment,null,
    h(Section,{title:t.general},
      menu('language',t.language,languageOptions),
      menu('theme',t.theme,[['system',t.system],['light',t.light],['dark',t.dark]]),
      toggle('compact',t.compact,t.compactHelp)),
    h(Section,{title:t.chatList},
      toggle('showFolders',t.showFolders),
      toggle('showSizes',t.showSizes)),
    h(Section,{title:t.onLaunch},
      menu('initialScope',t.initialScope,scopes.map(id=>[id,sections[id]]))),
    h('button',{className:'link prefs-reset',onClick:()=>onChange(defaultPrefs),
      hidden:Object.keys(defaultPrefs).every(k=>defaultPrefs[k]===prefs[k])},t.resetPrefs));
}
function Shortcuts() {
  const {t}=useLocale();
  const group=(title,rows)=>h(Section,{title},
    rows.map(([label,keys])=>h(Setting,{key:label,label,control:h('span',{className:'keys'},
      keys.map(key=>h('kbd',{key},key)))})));
  return h(React.Fragment,null,
    group(t.chatList,[
      [t.findChat,['⌘','F']],[t.navigateRows,['↑','↓']],[t.toggleChat,[t.space]],
      [t.openChat,['↩']],[t.clearSearchOrSelection,['Esc']]]),
    group(t.conversation,[
      [t.switchChat,['←','→']],[t.scrollMessages,['↑','↓']],[t.returnToList,['Esc']]]),
    group(t.application,[
      [t.refreshList,['⌘','R']],[t.openTranscript,['⌘','O']],[t.switchSection,['⌘','1 / 2 / 3']],
      [t.settings,['⌘',',']],[t.shortcuts,['⌘','/']]]));
}
function About({warnings,version,refresh,listing,counts,bytes,onOpen}) {
  const {t,versionLabel,showBytes,countLabel,localize}=useLocale();
  return h(React.Fragment,null,
    h('div',{className:'about-brand'},imageMark(56),h('div',null,h('h2',null,'Codex Chat Cleaner'),
      h('p',{className:'version'},version ? versionLabel(version) : t.localChats))),
    h(Section,{title:t.localHistory,extra:'diagnostics',
      note:t.localNote},
      h(Setting,{label:listing?t.refreshing:counts?countLabel(counts.all)+' · '+showBytes(bytes):t.unavailable,
        control:h('button',{className:'soft',onClick:refresh,disabled:listing},glyph('reload',15,listing?'spin':''),t.refresh)}),
      warnings.map((text,i)=>h('div',{key:i,className:'diagnostic'},glyph('warning',16),h('span',null,localize(text))))),
    h(Section,{title:t.transcript},
      h(Setting,{label:t.savedConversation,help:t.transcriptHelp,
        control:h('button',{className:'soft',onClick:()=>onOpen('pickSnapshot')},t.open)})),
    h(Section,{title:t.howToDelete},
      h('div',{className:'explanation'},
        h('p',null,t.deleteSteps),
        h('p',null,t.deletionWarning))));
}

function AuxiliaryPane({panel,prefs,onChange,noticeView,back,...props}) {
  const {sections}=useLocale();
  return h('main',{className:'pane auxiliary','aria-label':sections[panel],key:panel},
    h(PaneTitle,null,sections[panel]),
    noticeView,
    h('div',{className:'pane-scroll',tabIndex:0,'aria-label':sections[panel]},
      panel==='settings' ? h(Settings,{prefs,onChange}) : panel==='shortcuts' ? h(Shortcuts) : h(About,props)));
}
