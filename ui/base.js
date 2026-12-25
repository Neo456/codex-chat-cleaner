'use strict';

const h = React.createElement;
const {useEffect, useLayoutEffect, useCallback, useMemo, useRef, useState} = React;
function bridge(method, parameters = {}) {
  const handler = window.webkit?.messageHandlers?.history;
  if (!handler) throw new Error(localeFor(document.documentElement.lang).t.disconnected);
  return handler.postMessage({method, ...parameters});
}

function normalize(value) {
  return String(value || '').trim().toLocaleLowerCase('ru').replaceAll('ё', 'е');
}

// An untitled record can be found using either generated placeholder, even
// after switching the UI language. A real user title is indexed verbatim.
const untitledAliases=interfaceCopy.untitled.map(normalize).join('\n');
const chatNeedle=chat=>(chat.title?normalize(chat.title):untitledAliases)+'\n'+chat.id.toLowerCase();

// Invalid metadata in one transcript must not prevent the entire list from rendering.
function validTime(seconds) {
  return Number.isFinite(seconds) && seconds > 0 && seconds <= 8640000000000;
}
function formatTime(seconds, format) {
  return validTime(seconds) ? format.format(seconds * 1000) : '';
}

const icons = {
  search:'M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 0 1 15 0ZM16 16l5 5',
  folder:'M3 7V5.8A1.8 1.8 0 0 1 4.8 4h4.5l2.4 2.5H19A2 2 0 0 1 21 8.5v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7Zm.2 2.5H21',
  open:'M2.5 16V6a2 2 0 0 1 2-2h5l2.4 2.4H18a2 2 0 0 1 2 2M4.6 19.5h13.8a2 2 0 0 0 1.9-1.4l1.8-6a1 1 0 0 0-1-1.3H6.5a1 1 0 0 0-1 .7l-2.6 6a1.5 1.5 0 0 0 1.7 2Z',
  reload:'M20 5v5h-5M4 19v-5h5M4.5 8a8.5 8.5 0 0 1 14.8-.5L20 10M4 14l.7 2.5a8.5 8.5 0 0 0 14.8-.5',
  disk:'M3 13l2.2-7.5A2 2 0 0 1 7 4h10a2 2 0 0 1 1.8 1.5L21 13m-16-1h14a2 2 0 0 1 2 2v3.5a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V14a2 2 0 0 1 2-2Zm2 3.8h.1m3.3 0h.1',
  chat:'M20.5 11.5c0 4.6-3.8 8-8.6 8a9.9 9.9 0 0 1-3.8-.75L3.2 20.2l1.35-4.4a7.5 7.5 0 0 1-1.3-4.3c0-4.6 3.85-8 8.65-8s8.6 3.4 8.6 8Z',
  archive:'M3 4h18v4H3zm1.5 4v10.5A1.5 1.5 0 0 0 6 20h12a1.5 1.5 0 0 0 1.5-1.5V8M10 12h4',
  trash:'M3.5 6.5h17M9 6V3.5h6V6M6 7l.85 12A2 2 0 0 0 9 21h6a2 2 0 0 0 2.15-2L18 7m-8 3.5v6.8m4-6.8v6.8',
  sort:'M8 20V4m-4 4 4-4 4 4m4-4v16m-4-4 4 4 4-4',
  right:'m9 6 6 6-6 6', left:'m15 6-6 6 6 6', down:'m6 9 6 6 6-6',
  external:'M6 18 18 6M7 6h11v11', back:'M20 12H4m7-7-7 7 7 7',
  close:'m6 6 12 12M18 6 6 18', check:'m4 12 5 5L20 6',
  info:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM12 11v5m0-9v.3',
  attachment:'m9 12.5 6.4-6.4a2.1 2.1 0 0 1 3 3l-8 8a4.2 4.2 0 0 1-6-6l8.4-8.4m-6 10.7 7.6-7.6M4 17a6.4 6.4 0 0 0 10 2l7-7',
  user:'M16 8a4 4 0 1 1-8 0 4 4 0 0 1 8 0ZM4.5 20a7.5 6 0 0 1 15 0',
  prompt:'m5 7 5 5-5 5m8 0h6', more:'M4 7h16M4 12h16M4 17h10',
  warning:'M10.3 4a2 2 0 0 1 3.4 0l8 14a2 2 0 0 1-1.7 3H4a2 2 0 0 1-1.7-3ZM12 9v4m0 4h.01',
  lock:'M7 10V7a5 5 0 1 1 10 0v3M5 10h14v11H5ZM12 14v3',
  choice:'m8 9 4-4 4 4m-8 6 4 4 4-4',
  clock:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM12 6.5V12l3.75 2.2',
  command:'M9 9H6a3 3 0 1 1 3-3v12a3 3 0 1 1-3-3h12a3 3 0 1 1-3 3V6a3 3 0 1 1 3 3Z',
  gear:'M10 3V1.6h4V3a2 2 0 0 0 3.4 1.4l1-1 2.8 2.8-1 1A2 2 0 0 0 21.6 10H23v4h-1.4a2 2 0 0 0-1.4 3.4l1 1-2.8 2.8-1-1A2 2 0 0 0 14 21.6V23h-4v-1.4a2 2 0 0 0-3.4-1.4l-1 1-2.8-2.8 1-1A2 2 0 0 0 2.4 14H1v-4h1.4a2 2 0 0 0 1.4-3.4l-1-1 2.8-2.8 1 1A2 2 0 0 0 10 3Zm2 5a4 4 0 1 0 0 8 4 4 0 1 0 0-8',
  pages:'M9 3h10v14h-3M5 7h10v14H5Z'
};

function glyph(name, size = 16, extra = '') {
  return h('svg', {className:'glyph '+extra, width:size, height:size, viewBox:'0 0 24 24', fill:'none',
    stroke:'currentColor', strokeWidth:1.75, strokeLinecap:'round', strokeLinejoin:'round',
    focusable:'false','aria-hidden':true}, h('path',{d:icons[name]}));
}
const scopes = ['all','active','archive'];
const defaultPrefs = Object.freeze({language:'en',theme:'system',initialScope:'all',showFolders:true,showSizes:true,compact:false});
const initialPrefs = {...defaultPrefs, ...window.cleanerPreferences,
  language:localeFor(window.cleanerPreferences?.language).language};
const classList = (...classes) => classes.filter(Boolean).join(' ');
const imageMark = (size=38) => h('img',{src:'brand.svg',className:'app-mark',alt:'',width:size,height:size,draggable:false});
const iconButton = (icon,label,onClick,disabled=false,extra='',size=17) => h('button',{
  className:'icon-button '+extra,'aria-label':label,title:label,onClick,disabled},glyph(icon,size));
function PaneTitle({children,detail,live=false}) {
  return h('header',{className:'pane-title'},
    h('h1',{className:'truncate',tabIndex:-1},children),
    h('span',{className:'metrics truncate','aria-live':live?'polite':undefined,'aria-atomic':true},detail));
}
function Notice({notice,onClose}) {
  const {t}=useLocale();
  useEffect(()=>{
    if (!notice || notice.error) return;
    const timeout=setTimeout(onClose,4500);
    return ()=>clearTimeout(timeout);
  },[notice,onClose]);
  if(!notice) return null;
  return h('section',{role:notice.error?'alert':'status',className:classList('notice',notice.error&&'error')},
    glyph(notice.error?'warning':'check',17),
    h('div',null,notice.textKey?t[notice.textKey]:notice.text,
      !!notice.detail?.length && h('ul',null,notice.detail.map((text,i)=>h('li',{key:i},text)))),
    iconButton('close',t.dismiss,onClose));
}
function Choice({icon,label,value,onChange,options,disabled,extra='',title,setting}) {
  const languageMenu=setting==='language';
  const name = options.find(o=>o[0]===value)?.[1] || options[0][1];
  return h('label',{className:classList('choice',icon,extra,disabled&&'disabled'),title:title||name},
    icon && glyph(icon,16), h('span',{className:'truncate',lang:languageMenu?value:undefined},name), glyph(icon?'down':'choice',icon?12:16,'select-indicator'),
    h('select',{'aria-label':label,'data-setting':setting,value,disabled,onChange:e=>onChange(e.target.value)},
      options.map(([key,title])=>h('option',{key,value:key,lang:languageMenu?key:undefined},title))));
}
function Empty({icon,title,description,action,onAction,loading=false}) {
  return h('div',{className:'empty-list',role:'status'},
    h('div',{className:'empty-icon'},glyph(icon,26,loading?'spin':'')),
    h('strong',null,title),
    description && h('p',null,description),
    action && h('button',{className:'soft',onClick:onAction},action));
}
