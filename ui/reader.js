'use strict';

function FormattedText({text}) {
  // Very long untrusted text remains plain and selectable without producing
  // tens of thousands of inline React elements or a long regex pass.
  if(text.length>200000) return h('div',{className:'message-body message-text'},text);
  const blocks = [];
  let buffer = [];
  let delimiter = null;
  const flush = kind => {
    if (buffer.length) blocks.push({kind, text:buffer.join('\n')});
    buffer = [];
  };
  for (const line of text.split('\n')) {
    const fence = line.match(/^\s{0,3}(\x60{3,}|~{3,})(.*)$/);
    if (fence && !delimiter) {
      flush('text');
      delimiter = fence[1];
    } else if (fence && fence[1].startsWith(delimiter) && !fence[2].trim()) {
      flush('code');
      delimiter = null;
    } else {
      buffer.push(line);
    }
  }
  flush(delimiter ? 'code' : 'text');
  return h('div', {className:'message-body'}, blocks.map((block, index) => {
    if (block.kind === 'code') return h('pre', {className:'code-block', key:index}, h('code', null, block.text));
    const spans = block.text.split(/(\*\*[^*\n]+\*\*|\x60[^\x60\n]+\x60)/g);
    return h('div', {className:'message-text', key:index}, spans.map((part, point) => {
      if (point % 2 === 0) return part;
      if (part.startsWith('**')) return h('strong', {key:point}, part.slice(2,-2));
      return h('code', {key:point}, part.slice(1,-1));
    }));
  }));
}


function Message({message,imported}) {
  const {t,localeTime}=useLocale();
  const role=message.author==='user'?'user':message.author==='plan'?'plan':'assistant';
  const speaker=role==='user'?t.you:role==='plan'?t.plan:imported?'ChatGPT':'Codex';
  return h('article',{className:'article '+role},
    h('header',{className:'message-heading'},
      h('span',{className:'message-author'},h('span',{className:'avatar'},glyph(role==='user'?'user':role==='plan'?'more':'prompt',16)),
        speaker,message.phase==='commentary' && h('span',{className:'archive-tag'},t.progress)),
      h('time',null,formatTime(message.time,localeTime))),
    message.text && h(FormattedText,{text:message.text}),
    (message.attachments||[]).map((name,index)=>h('span',{className:'attachment',key:index},glyph('attachment',16),name)));
}


const MemoMessage=React.memo(Message);

function Reader({current,reading,messages,cursor,olderBusy,older,marked,locked,mark,readerIndex,count,
                 onStep,onOriginal,onBack,onReveal,scroller,noticeView,failure,retry,refreshing}) {
  const {t,showBytes,folderName,position,localize,titleOf}=useLocale();
  const local=current.kind==='local', chat=local?current.chat:null;
  const title=local?titleOf(chat):current.title;
  const path=local ? (chat.archived?t.archive:t.active)+' · '+folderName(chat.folder)+' · '+showBytes(chat.bytes) : t.transcript;
  return h('main',{className:'pane reader','aria-label':t.conversation},
    h(PaneTitle,null,local?t.conversation:t.transcript),
    h('header',{className:'detail-header'},
      iconButton('left',t.backTip,onBack,false,'back',19),
      h('div',{className:'detail-title'},
        h('h2',{title,className:'truncate'},title),
        h('p',{className:'detail-meta truncate',title:chat?.folder},path)),
      (local||current.original) && h('button',{className:'soft original',onClick:onOriginal},
        local?t.inCodex:t.inChatGPT,glyph('external',15))),
    chat?.protectedReason && h('div',{className:'protected-info',role:'note'},glyph('lock',16),
      h('span',null,localize(chat.protectedReason)),
      h('button',{className:'soft',onClick:onReveal},glyph('folder',15),t.finder)),
    noticeView,
    reading ? h(Empty,{icon:'reload',title:t.opening,loading:true})
      : failure ? h(Empty,{icon:'warning',title:t.cannotOpen,description:failure,
          action:refreshing?null:t.refreshRetry,onAction:retry})
      : h('div',{className:'transcript',ref:scroller,tabIndex:0,'aria-label':t.messages},
          h('div',{className:'message-stack'},
            cursor && h('button',{className:'older soft',disabled:olderBusy||refreshing,onClick:older},
              glyph('reload',15,olderBusy?'spin':''),olderBusy?t.loading:t.earlier),
            !messages.length && h(Empty,{icon:'chat',title:t.noMessages}),
            messages.map((message,index)=>h(MemoMessage,{key:message.id+'-'+(messages.length-index),message,imported:!local})))),
    h('footer',{className:'batch reader-bar'},
      !local ? h('span',{className:'status'},t.protected)
        : chat.protectedReason ? h('span',{className:'status'},glyph('lock',14),t.protected)
        : h('label',{className:'reader-check'},h('input',{type:'checkbox',className:'checkbox',
            disabled:locked||!!failure||reading,checked:marked.has(chat.id),
            onChange:e=>mark(chat.id,e.target.checked)}),t.mark),
      local && readerIndex>=0 ? h('div',{className:'reader-steps'},
        iconButton('left',t.previous,()=>onStep(-1),readerIndex<=0,'previous'),
        h('span',null,position(readerIndex+1,count)),
        iconButton('right',t.next,()=>onStep(1),readerIndex>=count-1,'next'))
        : h('button',{className:'soft',onClick:onBack},t.back)));
}
