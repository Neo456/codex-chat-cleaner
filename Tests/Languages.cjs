'use strict';
// A single mounted app must change languages without translating user data,
// reloading the history or losing a selection, filter, focus or saved position.
const assert=require('node:assert/strict');
const {launch,createChats}=require('./Browser.cjs');
const source=process.argv[2];

async function testSwitching(){
  const chats=createChats(312);
  chats[0].title='Отчёт 語 • Settings';
  chats[0].folder='/test/Archive';
  chats[1].title='Настройки';
  chats[1].folder='';
  chats[2].title='';
  chats[3].title='Чат без названия';
  chats[4].protectedReason={en:'A related file is locked.',ru:'Связанный файл заблокирован.'};
  const warnings=[{en:'One file was skipped.',ru:'Один файл пропущен.'}];
  const {page:p,errors,close}=await launch({chats,source,warnings});
  const first=s=>p.locator(s).first();
  const scope=s=>first('[data-section="'+s+'"]').click();
  const choose=first('select[data-setting=language]');
  const lang=()=>p.locator('html').getAttribute('lang');
  const label=sel=>first(sel).innerText();
  const row=i=>'[data-id="chat-'+i+'"]';
  const press=key=>p.keyboard.press(key);
  const assertLang=async(code)=>{
    assert.equal(await lang(),code);
    assert.equal(await choose.inputValue(),code);
    assert.equal(await choose.getAttribute('aria-label'),code==='ru'?'Язык':'Language');
    assert.equal(await label('.auxiliary h1'),code==='ru'?'Настройки':'Settings');
    assert.equal(await label('[data-section=archive] .nav-text'),code==='ru'?'Архив':'Archive');
  };
  const setLang=async(code)=>{
    await choose.focus();
    await choose.selectOption(code);
    await assertLang(code);
    assert.equal(await p.evaluate(()=>document.activeElement?.dataset.setting),'language');
  };
  const goBack=()=>scope('all');
  try{
    assert.equal(await lang(),'en');
    assert.equal(await label('.library h1'),'All Chats');
    assert.equal(await label(row(0)+' .chat-name'),chats[0].title);
    assert.equal(await label(row(1)+' .chat-name'),'Настройки');
    assert.equal(await label(row(1)+' .chat-folder'),'No folder');
    assert.equal(await label(row(2)+' .chat-name'),'Untitled chat');
    assert.equal(await label(row(3)+' .chat-name'),'Чат без названия');
    assert.equal(await label('.group-title'),'Today');
    assert.equal(await label(row(0)+' .file-size'),'1.8 MB');
    assert.equal(await label(row(2)+' .archive-tag'),'Archived');
    const formatters=await p.evaluate(()=>({
      missing:Object.keys(interfaceCopy).filter(key=>!interfaceCopy[key][0]||!interfaceCopy[key][1]),
      englishCopy:Object.keys(locales.en.t).filter(key=>/[а-яё]/i.test(locales.en.t[key])),
      counts:['en','ru'].map(lang=>[0,1,2,5,11,21,22,25].map(locales[lang].countLabel)),
      units:['en','ru'].map(lang=>[0,1024,1.5*1048576,1.25*1073741824].map(locales[lang].showBytes)),
      months:['en','ru'].map(lang=>groupFor({updated:new Date(2023,1,4).getTime()/1000},'new',Date.now(),locales[lang])),
      unknown:localeFor('invalid').language
    }));
    assert.deepEqual(formatters.missing,[]);
    assert.deepEqual(formatters.englishCopy,[]);
    assert.equal(formatters.unknown,'en');
    assert.deepEqual(formatters.counts[0],['0 chats','1 chat','2 chats','5 chats','11 chats','21 chats','22 chats','25 chats']);
    assert.deepEqual(formatters.counts[1],['0 чатов','1 чат','2 чата','5 чатов','11 чатов','21 чат','22 чата','25 чатов']);
    assert.deepEqual(formatters.units,[['0 KB','1 KB','1.5 MB','1.25 GB'],['0 КБ','1 КБ','1,5 МБ','1,25 ГБ']]);
    assert.deepEqual(formatters.months,['February 2023','Февраль 2023']);
    await scope('about');assert.match(await label('.diagnostic'),/One file was skipped/);
    await goBack();
    console.log('PASS  Default English, fallback, plurals, dates, units and untouched user titles');

    await first('#chat-search').fill('ОтЧеТ');
    await first('.folder select').selectOption('/test/Archive');
    await first('.sort select').selectOption('size');
    await first('.checkbox').check();
    await press('Meta+,');
    await assertLang('en');
    assert.deepEqual(await p.locator('[data-setting=language] option').evaluateAll(options=>
      options.map(o=>[o.value,o.textContent,o.lang])),[['en','English','en'],['ru','Русский','ru']]);
    assert.equal(await p.locator('.setting select').first().getAttribute('data-setting'),'language');
    await setLang('ru');
    assert.equal(await p.evaluate(()=>mock.settings.language),'ru');
    await goBack();
    assert.equal(await first('#chat-search').inputValue(),'ОтЧеТ');
    assert.equal(await first('.folder select').inputValue(),'/test/Archive');
    assert.equal(await first('.sort select').inputValue(),'size');
    assert.equal(await label('.group-title'),'От 1 до 10 МБ');
    assert.equal(await label('.selection'),'Выбрано 1 · 1,8 МБ');
    assert.equal(await label('.chat-name'),chats[0].title);
    assert.equal(await label('.chat-folder'),'Archive');
    await first('.chat-button').click();
    assert.equal(await label('.reader h1'),'Переписка');
    assert.equal(await label('.reader-steps span'),'1 из 1');
    assert.equal(await label('.user .message-author'),'Вы');
    assert.equal(await first('.reader-check input').isChecked(),true);
    await press('Escape');
    await first('#chat-search').fill('');
    await first('.folder select').selectOption('');
    await first('.sort select').selectOption('new');
    assert.equal(await label(row(1)+' .chat-folder'),'Без папки');
    assert.equal(await label(row(2)+' .chat-name'),'Чат без названия');
    await scope('about');assert.match(await label('.diagnostic'),/Один файл пропущен/);
    await scope('protected');await first('.chat-button').click();
    assert.match(await label('.protected-info'),/Связанный файл заблокирован/);
    assert.equal(await p.locator('.reader-check').count(),0);
    await scope('settings');await setLang('en');await scope('protected');
    await first('.chat-button').click();
    assert.match(await label('.protected-info'),/A related file is locked/);
    assert.equal(await label('.reader-steps span'),'1 of 1');
    assert.equal(await label('.user .message-author'),'You');
    assert.equal(await label('.reader .attachment'),'Отчёт за декабрь.pdf');
    assert.equal(await p.evaluate(()=>mock.issued.filter(r=>r.method==='list').length),1);
    console.log('PASS  Language order, keyboard focus, query, sort, folder, marks, reader and cached warnings');

    await goBack();
    await first('.list').evaluate(el=>{el.scrollTop=3540;});
    await p.waitForSelector('[data-row="60"]');
    const before=await first('.list').evaluate(el=>el.scrollTop);
    await scope('settings');
    await first('[data-setting=theme]').selectOption('dark');
    await first('[data-setting=initialScope]').selectOption('archive');
    for(let i=0;i<6;i++) await setLang(i%2===0?'ru':'en');
    assert.equal(await first('[data-setting=theme]').inputValue(),'dark');
    assert.equal(await first('[data-setting=initialScope]').inputValue(),'archive');
    assert.equal(await p.evaluate(()=>mock.settings.language),'en');
    await goBack();
    assert.ok(Math.abs((await first('.list').evaluate(el=>el.scrollTop))-before)<2);
    await scope('settings');
    await p.evaluate(()=>{mock.failSave=true;});
    await choose.selectOption('ru');
    await p.waitForSelector('.notice.error');
    await assertLang('en');
    await p.evaluate(()=>{mock.failSave=false;});
    await setLang('ru');
    assert.equal(await p.locator('.notice.error').count(),0);
    await first('.prefs-reset').click();
    await assertLang('en');
    assert.deepEqual(await p.evaluate(()=>mock.settings),
      {theme:'system',initialScope:'all',showFolders:true,showSizes:true,compact:false,language:'en'});
    assert.equal(await p.evaluate(()=>mock.issued.filter(req=>req.method==='delete').length),0);
    console.log('PASS  Rapid switches, scrolling, rollback after failed save and reset to English');

    await goBack();
    await first('#chat-search').fill('chat-0');
    await first('.checkbox').check();
    await p.evaluate(()=>{mock.changedIDs=['chat-0'];mock.delayList=true;window.dispatchEvent(new Event('refresh-chats'));});
    await p.waitForFunction(()=>!!mock.releaseList);
    await scope('settings');await setLang('ru');
    await p.evaluate(()=>{mock.delayList=false;mock.releaseList();});
    await p.waitForSelector('.notice');
    assert.match(await label('.notice'),/Отметки с изменённых/);
    await goBack();
    assert.ok(!(await first('.checkbox').isChecked()));
    await scope('settings');
    await setLang('en');
    await press('Escape');
    await p.waitForSelector('.library:not([hidden])');
    await first('#chat-search').fill('Untitled chat');
    await first(row(2)+' input').check();
    await scope('settings');await setLang('ru');await goBack();
    assert.equal(await first('#chat-search').inputValue(),'Untitled chat');
    assert.equal(await p.locator(row(2)+' input:checked').count(),1,
      'an untitled chat should still match the old placeholder after a language change');
    assert.equal(await label(row(2)+' .chat-name'),'Чат без названия');
    await first('#chat-search').fill('Чат без названия');
    await scope('settings');await setLang('en');await goBack();
    assert.equal(await p.locator(row(2)+' input:checked').count(),1);
    assert.equal(await label(row(2)+' .chat-name'),'Untitled chat');
    assert.equal(await label(row(3)+' .chat-name'),'Чат без названия');
    assert.deepEqual(errors,[]);
    console.log('PASS  Refresh during language change, stale selection and escape from picker');
  } finally {await close();}
}
testSwitching().catch(error=>{console.error(error);process.exitCode=1;});
