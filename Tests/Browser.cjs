'use strict';
// Browser tests use an isolated temporary directory and a simulated native bridge.
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');

const createChats=(n=312)=>{
  const samples=[
    ['Подготовить отчёт за декабрь','Отчёты',1.8],
    ['Обновить экран настроек','Mac App',0.465],
    ['Собрать иконки для приложения','Дизайн',4.2],
    ['Проверить синхронизацию с iCloud','Mac App',0.097],
    ['Верстка страницы портфолио','Сайт',2.4],
    ['Экспорт таблицы в CSV','Отчёты',0.81],
    ['Оптимизация загрузки изображений','Сайт',24.6],
    ['Разобрать логи сборки','Mac App',0.31],
    ['Сценарий демо для команды','Презентации',1.2],
    ['Настроить уведомления','Mac App',0.28],
    ['Календарь релизов','Планирование',0.056],
    ['Разметка документации API','Сайт',0.19],
    ['Макет главной страницы','Дизайн',0.8]
  ];
  return Array.from({length:n},(_,i)=>{
    const date=new Date();
    date.setDate(date.getDate()-(i<4?0:i<9?1:2+Math.floor((i-9)/5)));
    date.setHours([16,14,12,10,19,17,15,12,9][i]||16,[42,8,35,16,24,40,52,2,14][i]||0,0,0);
    const [title,folder,mb]=samples[i]||['Диалог '+i,'Проект '+(i%2),0.012];
    return {id:'chat-'+i,title,folder:'/test/'+folder,preview:'',updated:date.getTime()/1000-(i<9?0:(i-9)%5),
      archived:i===2||i===7||i>=181,bytes:Math.round(mb*1048576)};
  });
};

async function launch({chats=createChats(),width=1000,height=696,scale=1,theme='light',warnings=[],source,preferences}={}){
  const temp=fs.mkdtempSync(path.join(os.tmpdir(),'cleaner-ui-'));
  const directory=source||temp;
  if(!source){
    fs.cpSync(path.join(__dirname,'../ui'),temp,{recursive:true});
    for(const name of ['react.production.min.js','react-dom.production.min.js']){
      fs.copyFileSync(path.join(__dirname,'../vendor/',name),path.join(temp,name));
    }
  }
  const browser=await chromium.launch({headless:true,
    executablePath:process.env.CHROME_PATH||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    args:['--disable-background-networking','--disable-sync','--no-default-browser-check']});
  const context=await browser.newContext({viewport:{width,height},colorScheme:theme,deviceScaleFactor:scale,offline:true});
  const page=await context.newPage();
  const errors=[];
  page.on('pageerror',error=>errors.push(String(error)));
  page.on('console',message=>{if(message.type()==='error')errors.push(message.text());});
  await page.addInitScript(({chats,warnings,preferences})=>{
    if(preferences) window.cleanerPreferences=Object.freeze(preferences);
    const mock=window.mock={chats,version:'1.4.0',warnings,changedIDs:[],issued:[],fail:false,snapshotAvailable:false};
    window.webkit={messageHandlers:{history:{postMessage:async request=>{
      mock.issued.push(request);
      switch(request.method){
      case 'list':
        if(mock.fail) throw new Error('Тест ошибки');
        if(mock.delayList) await new Promise(resolve=>mock.releaseList=resolve);
        return {...mock,chats:mock.chats.map(item=>({...item}))};
      case 'preferences':
        if(mock.failSave) throw new Error('Couldn’t save settings.');
        mock.settings=request.settings;
        return {saved:true};
      case 'history': {
        if(request.id===mock.delayChat) await new Promise(resolve=>mock.releaseChat=resolve);
        if(mock.failHistory) throw new Error('Тест ошибки чтения');
        if(request.cursor) return {messages:[{id:'early',author:'assistant',text:'Старое сообщение'}]};
        return {messages:[
          {id:'question',author:'user',text:'Подготовь краткое резюме за декабрь и выдели главное.',time:Date.now()/1000-250,attachments:[]},
          {id:'answer',author:'assistant',text:'**Готово.** За месяц команда выпустила две версии приложения.\n\n'+
            'В список изменений вошли быстрый поиск по проектам и новый экран экспорта.',time:Date.now()/1000-180,attachments:['Отчёт за декабрь.pdf']},
          {id:'test',author:'assistant',text:'Ответ '+request.id,attachments:[]}],
          cursor:{source:'db',before:3,item:'x'}};
      }
      case 'pickSnapshot':case 'snapshot':
        return mock.snapshot||{title:'Тестовый файл',messages:[{id:'sample',author:'assistant',text:'Из файла',attachments:[]}]};
      case 'delete':
        await new Promise(resolve=>setTimeout(resolve,80));
        if(mock.result?.removed) mock.chats=mock.chats.filter(item=>!mock.result.removed.includes(item.id));
        return mock.result||{cancelled:true};
      case 'reveal':return {count:2};case 'openOriginal':return {opened:true};
      default:throw new Error('Unexpected request '+request.method);
      }
    }}}};
  },{chats,warnings,preferences});
  await page.goto(pathToFileURL(path.resolve(directory,'index.html')).href);
  await page.waitForSelector('.library .list[aria-busy=false]',{timeout:5000}).catch(async e=>{
    console.error(errors);await browser.close();throw e;
  });
  page.setDefaultTimeout(4000);
  return {page,errors,close:async()=>{await browser.close();fs.rmSync(temp,{recursive:true,force:true});}};
}
module.exports={launch,createChats};
