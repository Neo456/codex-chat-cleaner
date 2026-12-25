'use strict';

// Values are always ordered like the language picker. These are interface
// strings only. File names, titles and chat content never enter this table.
const languageOptions = [['en','English'],['ru','Русский']];
const interfaceCopy = {
  onMac:['On this Mac','На этом Mac'],
  sections:['Sections','Разделы'],
  all:['All Chats','Все чаты'],
  active:['Active','Активные'],
  archive:['Archive','Архив'],
  archived:['Archived','Архив'],
  protected:['Read Only','Только чтение'],
  settings:['Settings','Настройки'],
  shortcuts:['Keyboard Shortcuts','Сочетания клавиш'],
  about:['About','О программе'],
  file:['Open File…','Открыть файл…'],
  saved:['This Conversation','Этот диалог'],
  fileTip:['Open a transcript (⌘O)','Открыть файл переписки (⌘O)'],
  shortcutsTip:['Keyboard Shortcuts (⌘/)','Сочетания клавиш (⌘/)'],
  settingsTip:['Settings (⌘,)','Настройки (⌘,)'],
  protectedTip:['Chats that can’t be deleted','Чаты, которые нельзя удалить'],
  warning:['Warnings available','Есть предупреждения'],
  general:['General','Основные'],
  language:['Language','Язык'],
  theme:['Theme','Тема'],
  system:['Match macOS','Как в macOS'],
  light:['Light','Светлая'],
  dark:['Dark','Тёмная'],
  compact:['Compact view','Компактный вид'],
  compactHelp:['Use shorter rows to fit more chats in the list.','Уменьшить высоту строк, чтобы видеть больше чатов.'],
  chatList:['Chat List','Список чатов'],
  showFolders:['Show folders','Показывать папки'],
  showSizes:['Show file sizes','Показывать размер файлов'],
  onLaunch:['On Launch','При запуске'],
  initialScope:['Open section','Открывать раздел'],
  resetPrefs:['Restore Defaults','Вернуть настройки по умолчанию'],

  findChat:['Find a chat','Найти чат'],
  navigateRows:['Move between chats','Перейти к другой строке'],
  toggleChat:['Select or deselect a chat','Отметить чат или снять отметку'],
  space:['Space','Пробел'],
  openChat:['Open a chat','Открыть чат'],
  clearSearchOrSelection:['Clear search or selection','Очистить поиск или снять выбор'],
  conversation:['Conversation','Переписка'],
  switchChat:['Previous or next chat','Предыдущий или следующий чат'],
  scrollMessages:['Scroll through messages','Прокрутить сообщения'],
  returnToList:['Return to the list','Вернуться к списку'],
  application:['Application','Приложение'],
  refreshList:['Refresh the list','Обновить список'],
  openTranscript:['Open a transcript','Открыть файл переписки'],
  switchSection:['Switch between chat lists','Открыть раздел со списком'],

  localChats:['Local Codex chats','Локальные чаты Codex'],
  localHistory:['History on This Mac','История на этом Mac'],
  localNote:['This list includes local Codex chats. Cloud conversations from ChatGPT aren’t included.','Здесь видны локальные чаты Codex. Облачные диалоги ChatGPT в список не входят.'],
  refreshing:['Refreshing…','Обновление…'],
  unavailable:['Chat list unavailable','Список недоступен'],
  refresh:['Refresh','Обновить'],
  transcript:['Transcript','Файл переписки'],
  savedConversation:['Saved conversation','Сохранённый диалог'],
  transcriptHelp:['Codex Chat Cleaner JSON file under 20 MB.','JSON в формате Codex Chat Cleaner, до 20 МБ.'],
  open:['Open…','Открыть…'],
  howToDelete:['How to Delete Chats','Как удалить чаты'],
  deleteSteps:['Select chats, quit ChatGPT and Codex with ⌘Q, then click Delete. Review the titles in the confirmation window.','Отметьте чаты в списке, закройте ChatGPT и Codex через ⌘Q и нажмите «Удалить». Проверьте названия в окне подтверждения.'],
  deletionWarning:['Deletion is permanent and may include child chats. The space you recover may differ from the file sizes shown.','Удаление необратимо и может затронуть дочерние чаты. Размер файлов в списке может отличаться от объёма, который освободится на диске.'],

  today:['Today','Сегодня'],
  yesterday:['Yesterday','Вчера'],
  recent:['Last 7 Days','Последние 7 дней'],
  unknownDate:['No date','Без даты'],
  noFolder:['No folder','Без папки'],
  untitled:['Untitled chat','Чат без названия'],
  largestGroup:['10 MB and up','От 10 МБ'],
  mediumGroup:['1 to 10 MB','От 1 до 10 МБ'],
  smallGroup:['Under 1 MB','Меньше 1 МБ'],
  newest:['Newest first','Сначала новые'],
  oldest:['Oldest first','Сначала старые'],
  largest:['Largest first','Сначала большие'],
  byTitle:['By title','По названию'],
  allFolders:['All folders','Все папки'],
  searchFilters:['Search and filters','Поиск и фильтры'],
  search:['Search by title or ID','Поиск по названию или ID'],
  searchLabel:['Search chats by title or ID','Поиск чатов по названию или ID'],
  clearSearch:['Clear search','Очистить поиск'],
  folderFilter:['Chat folder','Папка чата'],
  sortFilter:['Sort chats','Сортировка чатов'],
  refreshTip:['Refresh list (⌘R)','Обновить список (⌘R)'],
  unmark:['Deselect','Снять отметку'],
  mark:['Select for deletion','Отметить для удаления'],
  selectAll:['Select all','Выбрать все'],
  deselect:['Deselect all','Снять выбор'],
  clearAll:['Clear all selections','Снять все отметки'],
  allTip:['Select all eligible chats, including those outside the window','Отметить все доступные чаты, включая строки за краем окна'],
  deleting:['Deleting…','Удаление…'],
  delete:['Delete…','Удалить…'],
  you:['You','Вы'],
  plan:['Plan','План'],
  progress:['Progress','Ход работы'],
  backTip:['Back to list (Esc)','К списку (Esc)'],
  back:['Back to list','К списку'],
  inCodex:['Open in Codex','В Codex'],
  inChatGPT:['Open in ChatGPT','В ChatGPT'],
  finder:['Show in Finder','Показать в Finder'],
  opening:['Loading conversation…','Загрузка переписки…'],
  cannotOpen:['Couldn’t open the conversation','Не удалось открыть переписку'],
  refreshRetry:['Refresh and try again','Обновить и повторить'],
  messages:['Messages','Сообщения'],
  loading:['Loading…','Загрузка…'],
  earlier:['Show earlier messages','Показать более ранние сообщения'],
  noMessages:['No saved messages','Сохранённых сообщений нет'],
  previous:['Previous chat (←)','Предыдущий чат (←)'],
  next:['Next chat (→)','Следующий чат (→)'],

  disconnected:['Can’t connect to the app. Open CodexChatCleaner.app and refresh the list.','Нет связи с приложением. Откройте CodexChatCleaner.app и обновите список.'],
  dismiss:['Dismiss notification','Закрыть уведомление'],
  noLongerLocal:['This chat is no longer available in local history.','Чат больше не доступен в локальной истории.'],
  changed:['Changed chats were deselected. Review your selection.','Отметки с изменённых чатов сняты. Проверьте выбор.'],
  cacheWarning:['Some chats may still appear in the ChatGPT sidebar.','Некоторые записи могут остаться в боковой панели ChatGPT.'],
  refreshFailed:['Couldn’t refresh the list. Press ⌘R.','Не удалось перечитать список. Нажмите ⌘R.'],
  stale:['List not updated','Список не обновлён'],
  loadingList:['Loading chats…','Загрузка чатов…'],
  retry:['Try again','Повторить'],
  noResults:['No matches','Ничего не найдено'],
  tryOther:['Try a different search or choose another folder.','Измените запрос или выберите другую папку.'],
  resetFilters:['Clear filters','Сбросить фильтры'],
  noArchive:['No archived chats yet','В архиве пока нет чатов'],
  noProtected:['No read-only chats','Нет чатов только для чтения'],
  noActive:['No active chats','Нет активных чатов'],
  emptyLibrary:['No local chats on this Mac','На этом Mac нет локальных чатов'],
  openJSON:['You can open a saved conversation from a JSON file.','Можно открыть сохранённую переписку из файла JSON.'],
  protectedHint:['Open a chat to check its related files.','Откройте чат, чтобы проверить связанные файлы.'],
  details:['Details','Подробности']
};

// Cache formatters once per language. UI state, selection, and file identifiers
// stay independent of presentation and never need a page or catalog reload.
function makeLocale(language) {
  const ru=language==='ru', region=ru?'ru-RU':'en-US';
  const t=Object.freeze(Object.fromEntries(Object.entries(interfaceCopy).map(([key,pair])=>[key,pair[ru?1:0]])));
  const sections=Object.fromEntries(['all','active','archive','protected','settings','shortcuts','about'].map(key=>[key,t[key]]));
  const sortOptions=[['new',t.newest],['old',t.oldest],['size',t.largest],['name',t.byTitle]];
  const collation=new Intl.Collator(region,{numeric:true,sensitivity:'base'});
  const dates=options=>new Intl.DateTimeFormat(region,options);
  const localeTime=dates({dateStyle:'short',timeStyle:'short'});
  const localeDate=dates({day:'numeric',month:'short',year:'numeric'});
  const timeOnly=dates({hour:'numeric',minute:'2-digit'});
  const dayOnly=dates({day:'numeric',month:'short'});
  const monthName=dates({year:'numeric',month:'long'});
  const number=new Intl.NumberFormat(region,{maximumFractionDigits:0}).format;
  const decimal1=new Intl.NumberFormat(region,{maximumFractionDigits:1});
  const decimal2=new Intl.NumberFormat(region,{maximumFractionDigits:2});
  const plurals=new Intl.PluralRules(region);
  const forms=ru?{one:'чат',few:'чата',many:'чатов',other:'чата'}:{one:'chat',other:'chats'};
  const showBytes=bytes=>{
    if(bytes>=1073741824) return decimal2.format(bytes/1073741824)+(ru?' ГБ':' GB');
    if(bytes>=1048576) return decimal1.format(bytes/1048576)+(ru?' МБ':' MB');
    return number(bytes>0?Math.max(1,Math.round(bytes/1024)):0)+(ru?' КБ':' KB');
  };
  const position=(n,total)=>number(n)+(ru?' из ':' of ')+number(total);
  return Object.freeze({language,t,sections,sortOptions,collation,localeTime,localeDate,timeOnly,dayOnly,monthName,showBytes,
    localize:value=>typeof value==='string'?value:(value?.[language]||value?.en||''),
    folderName:path=>(path==='/'?'/':path.split('/').filter(Boolean).at(-1))||t.noFolder,
    titleOf:chat=>chat.title||t.untitled,
    number,
    countLabel:n=>number(n)+' '+forms[plurals.select(n)],
    versionLabel:version=>(ru?'Версия ':'Version ')+version,
    markLabel:title=>ru?'Отметить «'+title+'»':'Select “'+title+'”',
    openLabel:title=>ru?'Открыть «'+title+'»':'Open “'+title+'”',
    selectAllLabel:n=>(ru?'Выбрать все доступные чаты (':'Select all eligible chats (')+number(n)+')',
    selectedLabel:n=>ru?'Выбрано '+number(n):number(n)+' selected',
    position,
    processed:(n,total)=>(ru?'Обработано ':'Processed ')+position(n,total),
    deleted:(n,total)=>(ru?'Удалено ':'Deleted ')+position(n,total)+'.',
    found:(n,total)=>(ru?'Найдено ':'Showing ')+position(n,total)
  });
}
const locales=Object.freeze({en:makeLocale('en'),ru:makeLocale('ru')});
const localeFor=language=>language==='ru'?locales.ru:locales.en;
const LocaleContext=React.createContext(locales.en);
const useLocale=()=>React.useContext(LocaleContext);
