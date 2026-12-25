'use strict';
// "node Tests/UI.cjs [path-to-built-UI]" with Playwright and local Chrome.
// Navigation stays on a local page. No CLI, system picker or real chat storage.
const assert=require('node:assert/strict');
const {launch,createChats}=require('./Browser.cjs');
const source=process.argv[2];
async function scenarios(language) {
  const ru=language==='ru';
  const chats=createChats();
  chats[4].protectedReason={en:'Check related files',ru:'Проверить связанные файлы'};
  chats[12].folder='';
  chats[10].folder='/home/Дизайн';
  const {page:p,errors,close}=await launch({chats,source,warnings:[{en:'Skipped test file',ru:'Пропущен тестовый файл'}],
    preferences:ru?{language}:undefined});
  const q=selector=>p.locator(selector).first();
  const click=selector=>q(selector).click();
  const press=key=>p.keyboard.press(key);
  const scope=s=>click('[data-section="'+s+'"]');
  const search=term=>q('#chat-search').fill(term);
  const at=async(selector,part)=>p.waitForFunction(([selector,part])=>document.querySelector(selector)?.textContent.includes(part),[selector,part]);
  const focus=selector=>p.waitForFunction(s=>document.activeElement?.matches(s),selector);
  const count=async n=>p.waitForFunction(n=>Number(document.querySelector('.row')?.getAttribute('aria-setsize'))===n,n);
  const refresh=async()=>p.evaluate(()=>window.dispatchEvent(new Event('refresh-chats')));
  const active=async id=>p.waitForFunction(id=>document.querySelector('.row.focused')?.dataset.id===id,id);
  const requests=method=>p.evaluate(method=>mock.issued.filter(req=>req.method===method),method);
  try{
    await count(312);
    assert.ok(await p.locator('.row').count()<32);
    await at('[data-section=active] .nav-count','179');
    await scope('archive');await count(133);
    await scope('active');await count(179);
    await scope('about');await at('.diagnostics',ru?'Пропущен тестовый файл':'Skipped test file');
    await at('.version','1.4.0');
    await scope('all');
    await search('  ОтЧеТ  ');await count(1);await active('chat-0');
    await press('Escape');await count(312);
    await search('CHAT-123');await active('chat-123');
    await click('.row .checkbox');
    await search('этого нет в архиве');
    await at('.empty-list',ru?'Ничего не найдено':'No matches');
    await click('.empty-list button');await count(312);
    assert.ok(await q('.danger').isDisabled());
    await q('.folder select').selectOption('(none)');
    await count(1);await active('chat-12');
    await q('.folder select').selectOption('/home/Дизайн');await count(1);
    assert.equal(await q('.choice.folder span').innerText(),'/home/Дизайн');
    await q('.folder select').selectOption('');
    await q('.sort select').selectOption('size');await active('chat-6');
    await q('.sort select').selectOption('old');await active('chat-311');
    await q('.sort select').selectOption('name');
    await q('.sort select').selectOption('new');await active('chat-0');
    console.log('PASS  Scopes, sorting, title and ID search, folder identity, reset and diagnostics');

    await p.evaluate(()=>{mock.delayChat='chat-0';});
    await click('.chat-button');
    await p.waitForFunction(()=>!!mock.releaseChat);
    await press('ArrowRight');
    await at('.transcript','Ответ chat-1');
    await p.evaluate(()=>{mock.delayChat=null;mock.releaseChat();});
    await p.waitForTimeout(60);
    assert.match(await q('.transcript').innerText(),/Ответ chat-1/);
    await click('.older');await at('.transcript','Старое сообщение');
    assert.equal(await p.locator('.older').count(),0);
    await click('.original');assert.equal((await requests('openOriginal'))[0].id,'chat-1');
    await press('ArrowLeft');await at('.transcript','Ответ chat-0');
    await press('Escape');await focus('.row.focused .chat-button');
    await press('Space');await at('.selection',ru?'1,8 МБ':'1.8 MB');
    await p.evaluate(()=>document.activeElement.dispatchEvent(new KeyboardEvent('keydown',{key:' ',repeat:true,bubbles:true,cancelable:true})));
    assert.ok(await q('.row input').isChecked());
    await press('Enter');await at('.transcript','Ответ chat-0');
    assert.ok(await q('.reader-check input').isChecked());
    await press('Meta+f');await focus('#chat-search');
    await press('ArrowDown');await focus('.row.focused .chat-button');
    await press('End');await focus('[data-row="311"] .chat-button');
    const y=await q('.list').evaluate(el=>el.scrollTop);
    assert.ok(y>12000);
    await press('Enter');await at('.transcript','Ответ chat-311');
    await press('Escape');await focus('[data-row="311"] .chat-button');
    assert.ok(Math.abs((await q('.list').evaluate(el=>el.scrollTop))-y)<2);
    await press('Home');await focus('[data-row="0"] .chat-button');
    await press('Escape');assert.ok(await q('.danger').isDisabled());
    await q('.list').evaluate(el=>{el.scrollTop=3700;});
    await p.waitForFunction(()=>!!document.querySelector('[data-row="60"]'));
    const firstVisible=()=>p.evaluate(()=>{
      const view=document.querySelector('.list').getBoundingClientRect();
      return [...document.querySelectorAll('.row')].find(row=>{
        const rect=row.getBoundingClientRect();
        return rect.top>=view.top&&rect.bottom<=view.bottom;
      })?.dataset.id;
    });
    const firstShown=await firstVisible();
    await press('Space');
    await active(firstShown);
    assert.ok(await q('.danger').isDisabled());
    await scope('settings');await click('.switch');await scope('all');
    assert.equal(await firstVisible(),firstShown,'preserve first visible row across density changes');
    await scope('settings');await click('.prefs-reset');
    assert.equal(await q('[data-setting=language]').inputValue(),'en');
    if(ru) await q('[data-setting=language]').selectOption('ru');
    await scope('all');
    assert.equal(await firstVisible(),firstShown,'preserve first visible row after reset');
    await press('Meta+f');await press('ArrowDown');await focus('[data-row="0"] .chat-button');
    console.log('PASS  Out-of-order replies, pagination, keyboard, navigation and scroll restoration');

    await scope('protected');await count(1);
    assert.equal(await p.locator('.row input').count(),0);
    assert.equal(await p.locator('.danger').count(),0);
    await click('.chat-button');await at('.protected-info',ru?'Проверить связанные файлы':'Check related files');
    await click('.protected-info button');
    assert.equal((await requests('reveal'))[0].id,'chat-4');
    assert.equal(await p.locator('.reader-check').count(),0);
    await press('Escape');await scope('all');await count(312);
    await click('.select-all input');await at('.selection',ru?'Выбрано 311':'311 selected');
    await click('.danger');
    await p.waitForFunction(()=>mock.issued.some(req=>req.method==='delete'));
    const batch=(await requests('delete'))[0].ids;
    assert.equal(batch.length,311);assert.ok(!batch.includes('chat-4'));assert.ok(batch.includes('chat-311'));
    await p.waitForSelector('.danger:enabled');
    assert.equal(await q('.select-all input').isChecked(),true);
    await click('.select-all input');
    await click('.row input');
    await p.evaluate(()=>{mock.fail=true;});
    await p.evaluate(()=>{for(let i=0;i<2;++i) window.dispatchEvent(new Event('refresh-chats'));});
    await at('.notice.error','Тест ошибки');
    assert.equal((await requests('list')).length,2);
    assert.ok(await q('.row input').isDisabled());assert.ok(await q('.danger').isDisabled());
    await p.evaluate(()=>{mock.fail=false;});
    await refresh();await p.waitForSelector('.row input:enabled');assert.ok(!(await q('.row input').isChecked()));
    await click('.row input');
    await p.evaluate(()=>{mock.changedIDs=['chat-0'];});
    await refresh();await at('.notice',ru?'Отметки с изменённых':'Changed chats were deselected');
    assert.ok(!(await q('.row input').isChecked()));
    await p.evaluate(()=>{mock.changedIDs=[];mock.delayList=true;});
    await refresh();await p.waitForFunction(()=>!!mock.releaseList);
    assert.ok(await q('.row input').isDisabled());
    await p.evaluate(()=>{mock.delayList=false;mock.releaseList();});
    await p.waitForSelector('.row input:enabled');
    await click('.row input');await click('[data-id=chat-1] input');
    await p.evaluate(()=>{mock.result={removed:['chat-0'],errors:{'chat-1':'Ошибка команды'},cacheWarning:true};});
    await click('.danger');await at('.notice.error',ru?'Удалено 1 из 2.':'Deleted 1 of 2.');
    await at('.notice.error','Ошибка команды');
    await count(311);await at('.selection',ru?'Выбрано 1':'1 selected');
    assert.equal(await p.locator('[data-id=chat-0]').count(),0);
    await click('.reset');
    console.log('PASS  Protected IDs, off-screen selection, cancellation, reload guards, partial delete and retry');

    await p.evaluate(()=>{mock.failHistory=true;});
    await click('.chat-button');await at('.reader','Тест ошибки чтения');
    await p.evaluate(()=>{mock.failHistory=false;});
    await click('.empty-list button');await at('.transcript','Ответ chat-1');
    await press('Escape');await scope('settings');
    await q('select[data-setting=theme]').selectOption('dark');
    await p.waitForSelector('html[data-palette=dark]');
    await click('.switch');await p.waitForFunction(()=>mock.settings.compact);
    await scope('all');await p.waitForSelector('.list-inside.compact');
    await scope('settings');await click('.prefs-reset');await p.waitForSelector('html[data-palette=light]');
    await p.evaluate(()=>{mock.snapshot={title:'Пример',messages:[
      {id:'m',author:'user',text:'<img src=x onerror="window.unsafe=1"> **Безопасный текст**'},
      {id:'n',author:'assistant',text:'~~~swift\nlet a = 1\n~~~'}]};});
    await scope('file');await at('.transcript','Безопасный текст');
    assert.equal(await p.locator('.article img').count(),0);
    assert.equal(await p.locator('.reader-check').count(),0);
    assert.equal(await q('.code-block').textContent(),'let a = 1');
    await press('Escape');await focus('.library h1');
    assert.deepEqual(errors,[]);
    console.log('PASS  History errors, preferences, dark mode and safe text rendering of saved files');
  } finally {await close();}
}
(async()=>{
  for(const language of ['en','ru']){
    console.log('Testing '+language);
    await scenarios(language);
  }
})().catch(err=>{console.error(err);process.exitCode=1;});
