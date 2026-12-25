"""Create new, synthetic histories only. Fails if the target already exists."""
import datetime as dt
import json
import os
from pathlib import Path
import sys
import uuid

root = Path(sys.argv[1]).absolute()
root.mkdir(mode=0o700, exist_ok=False)
(root / 'sessions').mkdir()
(root / 'archived_sessions').mkdir()
(root / 'fixtures-only').write_text('Synthetic data for Codex Chat Cleaner')
cases = [
    ('Подготовить отчёт за декабрь', 'Отчёты', 1.8, 0, '16:42'),
    ('Обновить экран настроек', 'Mac App', 0.465, 0, '14:08'),
    ('Собрать иконки для приложения', 'Дизайн', 4.2, 0, '12:35'),
    ('Проверить синхронизацию с iCloud', 'Mac App', 0.097, 0, '10:16'),
    ('Вёрстка страницы портфолио', 'Сайт', 2.4, 1, '19:24'),
    ('Экспорт таблицы в CSV', 'Отчёты', 0.81, 1, '17:40'),
    ('Оптимизация загрузки изображений', 'Сайт', 24.6, 1, '15:52'),
    ('Разобрать логи сборки', 'Mac App', 0.31, 1, '12:02'),
    ('Сценарий демо для команды', 'Презентации', 1.2, 1, '09:14'),
    ('Настроить уведомления', 'Mac App', 0.28, 2, '18:22'),
    ('Календарь релизов', 'Планирование', 0.056, 2, '13:10'),
    ('Разметка документации API', 'Сайт', 0.19, 3, '12:54'),
    ('Макет главной страницы', 'Дизайн', 0.8, 5, '09:20'),
    ('Сравнить форматы изображений', 'Дизайн', 0.032, 8, '17:15'),
    ('Обновить текст справки', 'Mac App', 0.074, 9, '20:12'),
    ('Тестирование поиска', 'Сайт', 1.3, 10, '12:14'),
    ('Собрать презентацию', 'Презентации', 0.35, 18, '13:12'),
    ('Исправить ошибку импорта', 'Mac App', 0.2, 24, '16:18'),
    ('Структура каталога', 'Каталог', 0.57, 34, '11:06'),
    ('Добавить фильтры', 'Каталог', 0.7, 42, '13:36')
]
def encode(value):
    return json.dumps(value,ensure_ascii=False,separators=(',',':'))+'\n'
def utc(date):
    return date.astimezone(dt.timezone.utc).isoformat(timespec='milliseconds').replace('+00:00','Z')
def message(role,text,date):
    return encode({'timestamp':utc(date),'type':'response_item',
        'payload':{'type':'message','role':role,'id':str(uuid.uuid4()),
        'content':[{'type':'input_text' if role=='user' else 'output_text','text':text}]}})

with (root/'session_index.jsonl').open('x') as index:
    for i,(title,folder,mb,days,at) in enumerate(cases):
        chat_id = str(uuid.uuid4())
        when = dt.datetime.combine(dt.date.today()-dt.timedelta(days=days),dt.time.fromisoformat(at)).astimezone()
        start = when-dt.timedelta(minutes=4)
        directory = root/'archived_sessions' if i in (2,7,10,15,16,19) else root/'sessions'/start.strftime('%Y/%m/%d')
        directory.mkdir(parents=True,exist_ok=True)
        file=directory/('rollout-'+start.strftime('%Y-%m-%dT%H-%M-%S-')+chat_id+'.jsonl')
        meta={'id':chat_id,'source':'cli','originator':'codex_cli_rs','cli_version':'0.0.0','model_provider':'openai',
            'cwd':str(root/folder),'timestamp':utc(start)}
        index.write(encode({'id':chat_id,'thread_name':title,'updated_at':utc(when)}))
        head=encode({'type':'session_meta','timestamp':utc(start),'payload':meta})
        if i==0:
            chat=message('user','Подготовь краткое резюме за декабрь. Выдели главное для команды.',start)
            chat+=message('assistant','**Итоги декабря**\n\nМы выпустили две версии приложения. Добавили поиск по проектам и новый экран экспорта.',start+dt.timedelta(minutes=1))
            chat+=message('user','Добавь результаты тестов и план на январь.',start+dt.timedelta(minutes=3))
            chat+=message('assistant','Все 48 проверок прошли. В январе займёмся синхронизацией и обновим справку.',when)
        elif i==1:
            chat=''.join(message('assistant','Сообщение '+str(j),start+dt.timedelta(seconds=j)) for j in range(1,54))
        else:
            chat=message('user',title,start)+message('assistant','Готово.',when)
        # Multiple bounded filler records keep the picker and size sorting realistic.
        body=(head+chat).encode()
        with file.open('xb') as f:
            f.write(body)
            remaining=round(mb*1048576)-len(body)
            while remaining>0:
                x=min(remaining,32000)
                f.write(b'{}'+b' '*(x-3)+b'\n' if x>=3 else b'\n'*x)
                remaining-=x
        os.utime(file,(when.timestamp(),when.timestamp()))

