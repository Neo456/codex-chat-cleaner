'use strict';
const assert=require('node:assert/strict');
const path=require('node:path');
const fs=require('node:fs');
const {launch,createChats}=require('./Browser.cjs');
const source=process.argv[2];
const exportDir=process.env.CLEANER_TEST_SCREENSHOTS;
const emit=async(page,file)=>{
  if(!exportDir) return;
  fs.mkdirSync(exportDir,{recursive:true});
  await page.waitForTimeout(240);
  await page.screenshot({path:path.join(exportDir,file+'.png')});
};
async function layout(language) {
  const cases=createChats(12000);
  const title='Документация — '+('ОченьДлинноеНазвание'.repeat(20));
  cases[1].title=title;
  cases[1].folder='/test/'+title;
  cases[1].protectedReason={en:'A related file has a different ID or an unreadable header. Deletion is disabled.',
    ru:'Есть связанный файл с другим ID или нечитаемым заголовком. Удаление отключено.'};
  cases[5].bytes=1999*1024*1024;
  cases.at(-1).updated=0;
  const {page,errors,close}=await launch({chats:cases,source,theme:'light',preferences:{language}});
  const p=page;
  const click=selector=>p.locator(selector).first().click();
  const scope=key=>click('[data-section="'+key+'"]');
  const bounds=async name=>{
    const report=await p.evaluate(()=>{
      const all=s=>[...document.querySelectorAll(s)].filter(el=>!!el.getClientRects().length);
      const issues=[];
      for(const el of all('.window,.pane,.sidebar,.side-nav,.nav-item,.controls,.command-bar,.search-wrap,.choice,.batch,.group-title,.row,.chat-button,.detail-header,.message-stack,.settings-group,.setting,.protected-info,.selection,.reader-steps,.status,.article,.notice,.empty-list')){
        if(el.scrollWidth>el.clientWidth+1) issues.push([el.className,el.scrollWidth,el.clientWidth]);
      }
      for(const el of all('.nav-item,.batch,.command-bar,.controls,.reader-steps,.detail-header')){
        let last=0;
        for(const child of [...el.children]){
          if(!child.getClientRects().length) continue;
          const r=child.getBoundingClientRect();
          if(r.right>innerWidth+.5 || r.bottom>innerHeight+.5 || r.left<-.5 || r.top<-.5) issues.push(['clipped',child.className]);
          if(!el.matches('.command-bar') && r.left<last-1) issues.push(['overlap',child.className]);
          last=r.right;
        }
      }
      for(const el of all('button,select,input')){
        if(!el.getAttribute('aria-label')&&!el.innerText.trim()&&!el.closest('label')&&!el.title) issues.push(['unlabeled',el.className]);
      }
      return issues;
    });
    assert.deepEqual(report,[],name);
  };
  try{
    await p.emulateMedia({reducedMotion:'reduce'});
    await p.waitForSelector('[data-id=chat-0]');
    const mounted=await p.locator('.row').count();
    assert.ok(mounted<35);
    await click('.select-all input');await click('[data-id=chat-0] input');
    assert.match(await p.locator('.selection').innerText(),language==='ru'?/11\s998/:/11,998/);
    const sizes=[[710,500],[755,575],[820,590],[845,620],[846,640],[900,645],[1000,696],[1440,900],[1920,1080]];
    for(const theme of ['light','dark']){
      await p.emulateMedia({colorScheme:theme,reducedMotion:'reduce'});
      await p.waitForSelector('html[data-palette='+theme+']');
      for(const [width,height] of sizes){
        await p.setViewportSize({width,height});
        await bounds(theme+' '+width+' list with 11998 selected');
      }
    }
    await p.setViewportSize({width:710,height:500});
    await emit(p,'stress-narrow-'+language);
    await click('.reset');
    await scope('protected');await click('.chat-button');
    await bounds('protected reader');await emit(p,'protected-reader-'+language);
    await scope('settings');await bounds('settings');
    await click('.switch');await scope('shortcuts');await bounds('shortcuts');
    await scope('about');await bounds('about');
    await scope('all');await bounds('compact');
    await p.locator('.folder select').selectOption('/test/'+title);
    await bounds('long folder');
    await p.locator('.folder select').selectOption('');
    await p.locator('#chat-search').fill('Диалог 11999');
    await p.waitForSelector('[data-id=chat-11999]');await bounds('search end');
    await p.locator('#chat-search').fill('Пустой результат');
    await p.waitForSelector('.empty-list');await bounds('empty search');
    await click('.empty-list button');
    await p.evaluate(()=>{mock.chats=[];mock.snapshotAvailable=true;window.dispatchEvent(new Event('refresh-chats'));});
    await p.waitForSelector('[data-section=saved]');
    await bounds('empty library');
    await scope('saved');await bounds('snapshot');
    assert.deepEqual(errors,[]);
    console.log('PASS  12,000 chats with '+mounted+' rows mounted, 9 window sizes x 2 themes, protected state, long labels and empty views');
  } finally {await close();}
}
(async()=>{
  for(const language of ['en','ru']){
    console.log('Testing '+language);
    await layout(language);
  }
})().catch(err=>{console.error(err);process.exitCode=1;});
