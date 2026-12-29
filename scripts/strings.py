#!/usr/bin/env python3
"""Single source for all UI texts. Writes resources/<language>/element/string.json.

Edit the table, then run: python3 scripts/strings.py
Placeholders: %s for text, %d for numbers. Every language needs the same ones.
"""
import json
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), '..')
LANGS = ['base', 'ru', 'zh_CN', 'es']  # base is English, the fallback for every other language

APP = {
    'app_name': ['Synchronizer', 'Synchronizer', 'Synchronizer', 'Synchronizer'],
}

T = {
    # Shown by the system
    'module_desc': ['Syncs Google Contacts and Google Calendar with this device',
                    'Синхронизирует Google Контакты и Google Календарь с этим устройством',
                    '将 Google 通讯录和 Google 日历与本设备同步',
                    'Sincroniza Google Contactos y Google Calendar con este dispositivo'],
    'ability_desc': ['Contact and calendar sync', 'Синхронизация контактов и календаря', '联系人和日历同步',
                     'Sincronización de contactos y calendario'],
    'ability_label': ['Synchronizer', 'Synchronizer', 'Synchronizer', 'Synchronizer'],
    'read_contacts_reason': ['Used to find contacts that need to be copied to your Google account',
                             'Чтобы найти контакты, которые нужно скопировать в ваш аккаунт Google',
                             '用于查找需要复制到您 Google 账号的联系人',
                             'Para encontrar los contactos que hay que copiar a tu cuenta de Google'],
    'write_contacts_reason': ['Used to add and update contacts from your Google account',
                              'Чтобы добавлять и обновлять контакты из вашего аккаунта Google',
                              '用于添加和更新来自您 Google 账号的联系人',
                              'Para añadir y actualizar contactos de tu cuenta de Google'],
    'read_calendar_reason': ['Used to find calendar events that need to be copied to your Google account',
                             'Чтобы найти события, которые нужно скопировать в ваш аккаунт Google',
                             '用于查找需要复制到您 Google 账号的日程',
                             'Para encontrar los eventos que hay que copiar a tu cuenta de Google'],
    'write_calendar_reason': ['Used to add and update events from your Google calendars',
                              'Чтобы добавлять и обновлять события из ваших календарей Google',
                              '用于添加和更新来自您 Google 日历的日程',
                              'Para añadir y actualizar eventos de tus calendarios de Google'],

    # Tabs and common
    'tab_contacts': ['Contacts', 'Контакты', '通讯录', 'Contactos'],
    'tab_calendar': ['Calendar', 'Календарь', '日历', 'Calendario'],
    'tab_settings': ['Settings', 'Настройки', '设置', 'Ajustes'],
    'sync_now': ['Sync now', 'Синхронизировать', '立即同步', 'Sincronizar ahora'],
    'apply': ['Apply', 'Применить', '应用', 'Aplicar'],
    'cancel': ['Cancel', 'Отмена', '取消', 'Cancelar'],
    'open_settings': ['Open Settings', 'Открыть настройки', '打开设置', 'Abrir ajustes'],
    'read_only': ['Read-only on Google', 'Только чтение в Google', '在 Google 中为只读', 'Solo lectura en Google'],
    'not_synced': ['Not synced yet', 'Ещё не синхронизировано', '尚未同步', 'Aún no sincronizado'],
    'last_synced': ['Last synced %s', 'Последняя синхронизация: %s', '上次同步：%s', 'Última sincronización: %s'],
    'sync_off': ['Sync is turned off. Change it in Settings.',
                 'Синхронизация выключена. Её можно включить в настройках.',
                 '同步已关闭。可在设置中更改。',
                 'La sincronización está desactivada. Cámbialo en Ajustes.'],
    'contacts_not_allowed': ['Sign in with Google and allow access to contacts in Settings.',
                             'Войдите в Google и разрешите доступ к контактам в настройках.',
                             '请在设置中登录 Google 并允许访问通讯录。',
                             'Inicia sesión con Google y permite el acceso a los contactos en Ajustes.'],
    'calendar_not_allowed': ['Sign in with Google and allow access to calendars in Settings.',
                             'Войдите в Google и разрешите доступ к календарям в настройках.',
                             '请在设置中登录 Google 并允许访问日历。',
                             'Inicia sesión con Google y permite el acceso a los calendarios en Ajustes.'],
    'no_calendars': ['Choose which Google calendars to sync in Settings.',
                     'Выберите в настройках, какие календари Google синхронизировать.',
                     '请在设置中选择要同步的 Google 日历。',
                     'Elige en Ajustes qué calendarios de Google sincronizar.'],

    # Sync progress and results
    'comparing_contacts': ['Comparing contacts…', 'Сравнение контактов…', '正在比较联系人…', 'Comparando contactos…'],
    'comparing_calendar': ['Comparing %s…', 'Сравнение: %s…', '正在比较 %s…', 'Comparando %s…'],
    'syncing': ['Syncing… Keep the app open.', 'Синхронизация… Не закрывайте приложение.',
                '正在同步… 请保持应用打开。', 'Sincronizando… Mantén la aplicación abierta.'],
    'up_to_date': ['Everything is already up to date.', 'Всё уже синхронизировано.', '所有内容均已是最新。',
                   'Todo está al día.'],
    'done_changes': ['Done. Changes made: %d.', 'Готово. Изменений: %d.', '完成。已更改：%d。', 'Listo. Cambios: %d.'],
    'contacts_failed': ['Contacts not synced: %d. They will be retried next time. First problem: %s',
                        'Не удалось синхронизировать контактов: %d. Повторим в следующий раз. Первая ошибка: %s',
                        '未能同步的联系人：%d。下次将重试。第一个问题：%s',
                        'Contactos sin sincronizar: %d. Se reintentará la próxima vez. Primer problema: %s'],
    'events_failed': ['Events not synced: %d. They will be retried next time. First problem: %s',
                      'Не удалось синхронизировать событий: %d. Повторим в следующий раз. Первая ошибка: %s',
                      '未能同步的日程：%d。下次将重试。第一个问题：%s',
                      'Eventos sin sincronizar: %d. Se reintentará la próxima vez. Primer problema: %s'],
    'contacts_access_needed': ['Access to contacts is needed to sync them. Allow it in the system settings.',
                               'Для синхронизации нужен доступ к контактам. Разрешите его в настройках системы.',
                               '同步需要访问通讯录。请在系统设置中允许。',
                               'Se necesita acceso a los contactos para sincronizarlos. Permítelo en los ajustes del sistema.'],
    'calendar_access_needed': ['Access to calendars is needed to sync them. Allow it in the system settings.',
                               'Для синхронизации нужен доступ к календарям. Разрешите его в настройках системы.',
                               '同步需要访问日历。请在系统设置中允许。',
                               'Se necesita acceso a los calendarios para sincronizarlos. Permítelo en los ajustes del sistema.'],

    # Review before applying
    'review_title': ['Review changes', 'Проверьте изменения', '查看更改', 'Revisa los cambios'],
    'review_add_device': ['Add to this device', 'Добавить на это устройство', '添加到本设备', 'Añadir a este dispositivo'],
    'review_update_device': ['Update on this device', 'Обновить на этом устройстве', '在本设备上更新',
                             'Actualizar en este dispositivo'],
    'review_add_google': ['Add to Google', 'Добавить в Google', '添加到 Google', 'Añadir a Google'],
    'review_update_google': ['Update on Google', 'Обновить в Google', '在 Google 中更新', 'Actualizar en Google'],
    'review_delete_device': ['Delete from this device', 'Удалить с этого устройства', '从本设备删除',
                             'Eliminar de este dispositivo'],
    'review_delete_google': ['Delete from Google', 'Удалить из Google', '从 Google 删除', 'Eliminar de Google'],
    'names_and_more': ['%s and %d more', '%s и ещё %d', '%s 等 %d 项', '%s y %d más'],

    # Settings
    'google_account': ['Google account', 'Аккаунт Google', 'Google 账号', 'Cuenta de Google'],
    'intro': ['Sign in to keep contacts and calendars on this device and in your Google account the same.',
              'Войдите, чтобы контакты и календари на этом устройстве и в аккаунте Google были одинаковыми.',
              '登录后，本设备与您的 Google 账号中的联系人和日历将保持一致。',
              'Inicia sesión para que los contactos y calendarios de este dispositivo y de tu cuenta de Google sean los mismos.'],
    'sign_in': ['Sign in with Google', 'Войти через Google', '使用 Google 登录', 'Iniciar sesión con Google'],
    'sign_out': ['Sign out', 'Выйти', '退出登录', 'Cerrar sesión'],
    'missing_access': ['Some access was not granted. Sign in again to allow both contacts and calendars.',
                       'Доступ выдан не полностью. Войдите снова и разрешите доступ к контактам и календарям.',
                       '部分权限未获授予。请重新登录并允许访问通讯录和日历。',
                       'No se concedió todo el acceso. Vuelve a iniciar sesión y permite contactos y calendarios.'],
    'allow_access': ['Allow access', 'Разрешить доступ', '允许访问', 'Permitir acceso'],
    'sync_direction': ['Sync direction', 'Направление', '同步方向', 'Dirección'],
    'mode_two_way': ['Two-way', 'В обе стороны', '双向', 'En ambos sentidos'],
    'mode_to_device': ['Google → this device only', 'Только Google → устройство', '仅 Google → 本设备',
                       'Solo Google → este dispositivo'],
    'mode_to_google': ['This device → Google only', 'Только устройство → Google', '仅本设备 → Google',
                       'Solo este dispositivo → Google'],
    'mode_off': ['Off', 'Выключено', '关闭', 'Desactivado'],
    'calendar_explained': ['Each chosen calendar gets its own copy on this device. Only events in those copies are synced.',
                           'Для каждого выбранного календаря на устройстве создаётся копия. Синхронизируются только события в этих копиях.',
                           '每个所选日历都会在本设备上有一个副本。只同步这些副本中的日程。',
                           'Cada calendario elegido tiene su propia copia en este dispositivo. Solo se sincronizan los eventos de esas copias.'],
    'choose_calendars': ['Choose calendars', 'Выбрать календари', '选择日历', 'Elegir calendarios'],
    'stop_syncing': ['Stop syncing', 'Отключить', '停止同步', 'Dejar de sincronizar'],
    'stop_syncing_title': ['Stop syncing %s?', 'Отключить синхронизацию «%s»?', '停止同步“%s”？',
                           '¿Dejar de sincronizar %s?'],
    'stop_syncing_message': ['Its copy is removed from this device. Google Calendar is not changed.',
                             'Копия будет удалена с этого устройства. Google Календарь не изменится.',
                             '其副本将从本设备删除。Google 日历不会更改。',
                             'Su copia se elimina de este dispositivo. Google Calendar no cambia.'],
    'app_section': ['App', 'Приложение', '应用', 'Aplicación'],
    'language': ['Language', 'Язык', '语言', 'Idioma'],
    'language_system': ['System default', 'Как в системе', '跟随系统', 'Predeterminado del sistema'],
    'about_and_help': ['About and help', 'О приложении и справка', '关于和帮助', 'Acerca de y ayuda'],
    'advanced_section': ['Advanced settings', 'Дополнительные настройки', '高级设置', 'Configuración avanzada'],
    'custom_client_explained': [
        'Sign in with your own Google OAuth client instead of the built-in one. In Google Cloud, enable the People '
        'API and the Google Calendar API and create a client ID of type Desktop app. Leave empty to use the built-in '
        'client.',
        'Входить через собственный OAuth-клиент Google вместо встроенного. В Google Cloud включите People API и '
        'Google Calendar API и создайте client ID типа «Приложение для ПК» (Desktop app). Оставьте пустым, чтобы '
        'использовать встроенный клиент.',
        '使用您自己的 Google OAuth 客户端登录，而不是内置客户端。在 Google Cloud 中启用 People API 和 Google Calendar API，'
        '并创建类型为“桌面应用”（Desktop app）的客户端 ID。留空则使用内置客户端。',
        'Inicia sesión con tu propio cliente OAuth de Google en lugar del integrado. En Google Cloud, activa People '
        'API y Google Calendar API y crea un ID de cliente de tipo Aplicación de escritorio (Desktop app). Déjalo '
        'vacío para usar el cliente integrado.'],
    'client_id': ['Client ID', 'Client ID', '客户端 ID', 'ID de cliente'],
    'client_id_hint': ['123456-abc.apps.googleusercontent.com', '123456-abc.apps.googleusercontent.com',
                       '123456-abc.apps.googleusercontent.com', '123456-abc.apps.googleusercontent.com'],
    'client_secret': ['Client secret', 'Client secret', '客户端密钥', 'Secreto del cliente'],
    'save': ['Save', 'Сохранить', '保存', 'Guardar'],
    'use_built_in_client': ['Use built-in client', 'Встроенный клиент', '使用内置客户端', 'Usar cliente integrado'],
    'custom_client_signed_in': ['Sign out to change the client.', 'Чтобы сменить клиент, выйдите из аккаунта.',
                                '退出登录后才能更改客户端。', 'Cierra sesión para cambiar el cliente.'],
    'custom_client_in_use': ['Your own client is used for sign-in.', 'Для входа используется ваш клиент.',
                             '登录时使用您自己的客户端。', 'Se usa tu propio cliente para iniciar sesión.'],
    'custom_client_saved': ['Saved', 'Сохранено', '已保存', 'Guardado'],
    'loopback_done': ['Sign-in finished. You can return to the app.', 'Вход выполнен. Можно вернуться в приложение.',
                      '登录已完成。您可以返回应用。', 'Inicio de sesión completado. Puedes volver a la aplicación.'],
    'loopback_open_app': ['Open the app', 'Открыть приложение', '打开应用', 'Abrir la aplicación'],
    'client_help_link': ['How to get a client ID and secret', 'Как получить client ID и secret',
                         '如何获取客户端 ID 和密钥', 'Cómo obtener el ID y el secreto del cliente'],
    'client_help_title': ['Your own Google client', 'Свой клиент Google', '您自己的 Google 客户端',
                          'Tu propio cliente de Google'],
    'client_help_intro': [
        'Normally the app signs in with its built-in client. With your own client, sign-in goes through a Google '
        'Cloud project that you control. Setting it up is free and takes about 10 minutes. It is easiest on a '
        'computer; at the end you copy two values to this device. Button names below are as in the English Google '
        'Cloud console.',
        'Обычно приложение входит через встроенный клиент. Со своим клиентом вход идёт через ваш собственный проект '
        'Google Cloud. Это бесплатно и занимает около 10 минут. Удобнее всего делать это на компьютере, а в конце '
        'перенести два значения на это устройство. Названия кнопок ниже даны как в английской версии Google Cloud '
        'console.',
        '通常应用使用内置客户端登录。使用您自己的客户端时，登录会通过您自己掌控的 Google Cloud 项目进行。设置免费，'
        '大约需要 10 分钟。最好在电脑上操作，最后把两个值复制到本设备。下文中的按钮名称以英文版 Google Cloud 控制台为准。',
        'Normalmente la aplicación inicia sesión con su cliente integrado. Con tu propio cliente, el inicio de sesión '
        'pasa por un proyecto de Google Cloud que controlas tú. Configurarlo es gratis y lleva unos 10 minutos. Es más '
        'fácil en un ordenador; al final copias dos valores a este dispositivo. Los nombres de los botones son los de '
        'la consola de Google Cloud en inglés.'],
    'client_help_open_console': ['Open Google Cloud console', 'Открыть Google Cloud console',
                                 '打开 Google Cloud 控制台', 'Abrir la consola de Google Cloud'],
    'client_help_project_title': ['1. Create a project', '1. Создайте проект', '1. 创建项目', '1. Crea un proyecto'],
    'client_help_project_body': [
        'Open console.cloud.google.com and sign in with your Google account. Click the project picker at the top of '
        'the page, then "New project". Enter any name, for example "Synchronizer", and click "Create". Check that '
        'the new project is selected at the top before going on.',
        'Откройте console.cloud.google.com и войдите в свой аккаунт Google. Нажмите на выбор проекта вверху страницы, '
        'затем «New project». Введите любое название, например «Synchronizer», и нажмите «Create». Прежде чем '
        'продолжить, убедитесь, что вверху выбран новый проект.',
        '打开 console.cloud.google.com 并登录您的 Google 账号。点击页面顶部的项目选择器，然后点击“New project”。'
        '输入任意名称，例如“Synchronizer”，然后点击“Create”。继续之前，请确认顶部已选中新项目。',
        'Abre console.cloud.google.com e inicia sesión con tu cuenta de Google. Haz clic en el selector de proyectos '
        'de la parte superior y luego en "New project". Escribe cualquier nombre, por ejemplo "Synchronizer", y haz '
        'clic en "Create". Antes de seguir, comprueba que el proyecto nuevo está seleccionado arriba.'],
    'client_help_apis_title': ['2. Turn on the APIs', '2. Включите API', '2. 启用 API', '2. Activa las API'],
    'client_help_apis_body': [
        'Open the menu ☰ and go to "APIs & Services" → "Library". Search for "People API", open it and click '
        '"Enable". Then do the same for "Google Calendar API".',
        'Откройте меню ☰ и перейдите в «APIs & Services» → «Library». Найдите «People API», откройте его и нажмите '
        '«Enable». Затем сделайте то же самое для «Google Calendar API».',
        '打开菜单 ☰，进入“APIs & Services”→“Library”。搜索“People API”，打开并点击“Enable”。'
        '然后对“Google Calendar API”执行同样的操作。',
        'Abre el menú ☰ y ve a "APIs & Services" → "Library". Busca "People API", ábrela y haz clic en "Enable". '
        'Luego haz lo mismo con "Google Calendar API".'],
    'client_help_consent_title': ['3. Set up the consent screen', '3. Настройте экран согласия',
                                  '3. 设置同意屏幕', '3. Configura la pantalla de consentimiento'],
    'client_help_consent_body': [
        'Open the menu ☰ → "Google Auth Platform" and click "Get started". Enter any app name and your email as the '
        'support email. For "Audience" choose "External". Enter your email as the contact, agree to the policy and '
        'click "Create".',
        'Откройте меню ☰ → «Google Auth Platform» и нажмите «Get started». Введите любое название приложения и свою '
        'почту как адрес поддержки. В разделе «Audience» выберите «External». Укажите свою почту для связи, примите '
        'правила и нажмите «Create».',
        '打开菜单 ☰ →“Google Auth Platform”，点击“Get started”。输入任意应用名称，并将您的邮箱填为支持邮箱。'
        '“Audience”选择“External”。联系邮箱填写您的邮箱，同意政策后点击“Create”。',
        'Abre el menú ☰ → "Google Auth Platform" y haz clic en "Get started". Escribe cualquier nombre de aplicación '
        'y tu correo como correo de asistencia. En "Audience" elige "External". Indica tu correo de contacto, acepta '
        'la política y haz clic en "Create".'],
    'client_help_users_title': ['4. Add yourself as a test user', '4. Добавьте себя в тестировщики',
                                '4. 将自己添加为测试用户', '4. Añádete como usuario de prueba'],
    'client_help_users_body': [
        'In "Google Auth Platform" → "Audience", under "Test users", click "Add users". Enter the Google account you '
        'want to sync and click "Save". While the app is in testing, only these accounts can sign in.',
        'В «Google Auth Platform» → «Audience» в разделе «Test users» нажмите «Add users». Введите аккаунт Google, '
        'который хотите синхронизировать, и нажмите «Save». Пока приложение в режиме тестирования, войти могут '
        'только эти аккаунты.',
        '在“Google Auth Platform”→“Audience”的“Test users”下，点击“Add users”。输入要同步的 Google 账号并点击“Save”。'
        '应用处于测试阶段时，只有这些账号可以登录。',
        'En "Google Auth Platform" → "Audience", en "Test users", haz clic en "Add users". Escribe la cuenta de Google '
        'que quieres sincronizar y haz clic en "Save". Mientras la aplicación esté en pruebas, solo esas cuentas '
        'pueden iniciar sesión.'],
    'client_help_scopes_title': ['5. Add the permissions', '5. Добавьте разрешения', '5. 添加权限',
                                 '5. Añade los permisos'],
    'client_help_scopes_body': [
        'In "Google Auth Platform" → "Data Access", click "Add or remove scopes". Under "Manually add scopes", paste '
        'the two lines below, click "Add to table", then "Update" and "Save".',
        'В «Google Auth Platform» → «Data Access» нажмите «Add or remove scopes». В поле «Manually add scopes» '
        'вставьте две строки ниже, нажмите «Add to table», затем «Update» и «Save».',
        '在“Google Auth Platform”→“Data Access”中点击“Add or remove scopes”。在“Manually add scopes”中粘贴下面两行，'
        '点击“Add to table”，然后点击“Update”和“Save”。',
        'En "Google Auth Platform" → "Data Access", haz clic en "Add or remove scopes". En "Manually add scopes", '
        'pega las dos líneas de abajo, haz clic en "Add to table" y luego en "Update" y "Save".'],
    'client_help_client_title': ['6. Create the client', '6. Создайте клиент', '6. 创建客户端', '6. Crea el cliente'],
    'client_help_client_body': [
        'In "Google Auth Platform" → "Clients", click "Create client". For "Application type" choose "Desktop app" '
        '(not Android or iOS), enter any name and click "Create". A window shows the Client ID and the Client secret. '
        'Copy both now, or click "Download JSON": Google may not show the secret again. If you lose it, open the '
        'client and add a new secret.',
        'В «Google Auth Platform» → «Clients» нажмите «Create client». В «Application type» выберите «Desktop app» '
        '(не Android и не iOS), введите любое название и нажмите «Create». В окне появятся Client ID и Client '
        'secret. Скопируйте оба сразу или нажмите «Download JSON»: Google может больше не показать secret. Если вы '
        'его потеряли, откройте клиент и добавьте новый secret.',
        '在“Google Auth Platform”→“Clients”中点击“Create client”。“Application type”选择“Desktop app”'
        '（不是 Android 或 iOS），输入任意名称并点击“Create”。窗口中会显示 Client ID 和 Client secret。请立即复制两者，'
        '或点击“Download JSON”：Google 可能不会再次显示密钥。如果丢失，打开该客户端并添加新的密钥。',
        'En "Google Auth Platform" → "Clients", haz clic en "Create client". En "Application type" elige "Desktop '
        'app" (no Android ni iOS), escribe cualquier nombre y haz clic en "Create". Una ventana muestra el Client ID '
        'y el Client secret. Cópialos ahora o haz clic en "Download JSON": puede que Google no vuelva a mostrar el '
        'secreto. Si lo pierdes, abre el cliente y añade un secreto nuevo.'],
    'client_help_enter_title': ['7. Enter them in this app', '7. Введите их в приложении', '7. 在本应用中填写',
                                '7. Introdúcelos en esta aplicación'],
    'client_help_enter_body': [
        'Here, go to Settings → Advanced settings. Paste the Client ID (it ends with .apps.googleusercontent.com) and '
        'the Client secret (it starts with GOCSPX-), and tap Save. Then tap Sign in with Google. To move the values '
        'from a computer, send them to yourself in a note or message, and delete it afterwards. If you are signed in '
        'already, sign out first.',
        'Здесь откройте Настройки → Дополнительные настройки. Вставьте Client ID (заканчивается на '
        '.apps.googleusercontent.com) и Client secret (начинается с GOCSPX-) и нажмите «Сохранить». Затем нажмите '
        '«Войти через Google». Чтобы перенести значения с компьютера, отправьте их себе заметкой или сообщением, а '
        'потом удалите его. Если вы уже вошли, сначала выйдите.',
        '在本应用中打开 设置 → 高级设置。粘贴 Client ID（以 .apps.googleusercontent.com 结尾）和 Client secret'
        '（以 GOCSPX- 开头），点按“保存”。然后点按“使用 Google 登录”。如需从电脑传到手机，可以用笔记或消息发给自己，'
        '之后删除。如果您已登录，请先退出登录。',
        'Aquí, ve a Ajustes → Configuración avanzada. Pega el Client ID (termina en .apps.googleusercontent.com) y el '
        'Client secret (empieza por GOCSPX-) y toca Guardar. Después toca Iniciar sesión con Google. Para pasar los '
        'valores desde un ordenador, envíatelos en una nota o un mensaje y bórralo después. Si ya has iniciado '
        'sesión, cierra sesión primero.'],
    'client_help_warning_title': ['8. "Google hasn\'t verified this app"', '8. «Google не проверил это приложение»',
                                  '8. “Google 尚未验证此应用”', '8. "Google no ha verificado esta aplicación"'],
    'client_help_warning_body': [
        'Google shows this warning because the client is yours and has not been reviewed. That is expected. Tap '
        '"Continue" (on some screens "Advanced" first, then "Go to …"). Then tick the contacts and calendar '
        'permissions and continue. When the page says sign-in is finished, tap Open the app.',
        'Google показывает это предупреждение, потому что клиент ваш и не проходил проверку. Так и должно быть. '
        'Нажмите «Продолжить» (на некоторых экранах сначала «Дополнительные», затем «Перейти на …»). Отметьте '
        'разрешения для контактов и календаря и продолжите. Когда страница сообщит, что вход выполнен, нажмите '
        '«Открыть приложение».',
        'Google 显示此警告是因为该客户端属于您自己，且未经审核。这是正常的。点按“继续”（有些页面需先点“高级”，'
        '再点“转至……”）。然后勾选通讯录和日历权限并继续。页面提示登录已完成后，点按“打开应用”。',
        'Google muestra este aviso porque el cliente es tuyo y no se ha revisado. Es lo esperado. Toca "Continuar" '
        '(en algunas pantallas, primero "Configuración avanzada" y luego "Ir a …"). Marca los permisos de contactos '
        'y calendario y continúa. Cuando la página diga que el inicio de sesión ha terminado, toca Abrir la '
        'aplicación.'],
    'client_help_expiry_title': ['Signed out after 7 days?', 'Выход через 7 дней?', '7 天后被退出登录？',
                                 '¿Se cierra la sesión a los 7 días?'],
    'client_help_expiry_body': [
        'While "Audience" shows "Testing", Google ends the sign-in after 7 days and you have to sign in again. To '
        'avoid that, click "Publish app" in "Google Auth Platform" → "Audience". The app stays unverified, so the '
        'warning from step 8 remains, but for your own use that is fine.',
        'Пока в «Audience» указано «Testing», Google завершает вход через 7 дней, и приходится входить снова. Чтобы '
        'этого избежать, нажмите «Publish app» в «Google Auth Platform» → «Audience». Приложение останется '
        'непроверенным, поэтому предупреждение из шага 8 сохранится, но для личного использования это нормально.',
        '当“Audience”显示“Testing”时，Google 会在 7 天后结束登录，您需要重新登录。为避免这种情况，请在'
        '“Google Auth Platform”→“Audience”中点击“Publish app”。应用仍未经验证，因此第 8 步的警告仍会出现，但自用没有问题。',
        'Mientras "Audience" muestre "Testing", Google cierra la sesión a los 7 días y tienes que volver a iniciarla. '
        'Para evitarlo, haz clic en "Publish app" en "Google Auth Platform" → "Audience". La aplicación sigue sin '
        'verificar, así que el aviso del paso 8 se mantiene, pero para uso propio no es un problema.'],
    'client_help_privacy_title': ['Where the values are kept', 'Где хранятся значения', '这些值保存在哪里',
                                  'Dónde se guardan los valores'],
    'client_help_privacy_body': [
        'The client ID and secret are stored encrypted on this device only, and are sent only to Google. Use '
        'Use built-in client in Advanced settings to remove them.',
        'Client ID и secret хранятся в зашифрованном виде только на этом устройстве и отправляются только в Google. '
        'Чтобы удалить их, нажмите «Встроенный клиент» в дополнительных настройках.',
        '客户端 ID 和密钥仅以加密形式保存在本设备上，且只发送给 Google。要删除它们，请在高级设置中点按“使用内置客户端”。',
        'El ID y el secreto del cliente se guardan cifrados solo en este dispositivo y solo se envían a Google. Para '
        'borrarlos, toca Usar cliente integrado en la configuración avanzada.'],

    # Errors
    'error_generic': ['Something went wrong.', 'Что-то пошло не так.', '出现问题。', 'Algo salió mal.'],
    'error_not_configured': [
        'Set your Google client ID in GoogleConfig.ets and module.json5 (see README.md), or your own client under '
        'Advanced settings.',
        'Укажите Google client ID в GoogleConfig.ets и module.json5 (см. README.md) или свой клиент в '
        'дополнительных настройках.',
        '请在 GoogleConfig.ets 和 module.json5 中设置 Google client ID（参见 README.md），或在高级设置中填写您自己的客户端。',
        'Indica tu Google client ID en GoogleConfig.ets y module.json5 (ver README.md), o tu propio cliente en la '
        'configuración avanzada.'],
    'error_invalid_client': ['This does not look like a Google client ID.', 'Это не похоже на Google client ID.',
                             '这看起来不是 Google 客户端 ID。', 'Esto no parece un ID de cliente de Google.'],
    'error_secret_required': ['Enter the client secret too: Desktop app clients need it.',
                              'Укажите и client secret: он нужен клиентам типа Desktop app.',
                              '还请输入客户端密钥：桌面应用类型的客户端需要它。',
                              'Indica también el secreto del cliente: los clientes de escritorio lo necesitan.'],
    'error_wrong_request': ['This sign-in link does not belong to the current request. Try signing in again.',
                            'Эта ссылка входа не относится к текущему запросу. Попробуйте войти снова.',
                            '此登录链接不属于当前请求。请重新登录。',
                            'Este enlace de inicio de sesión no corresponde a la solicitud actual. Vuelve a intentarlo.'],
    'error_sign_in_incomplete': ['Google sign-in was not completed (%s).', 'Вход в Google не завершён (%s).',
                                 'Google 登录未完成（%s）。', 'No se completó el inicio de sesión con Google (%s).'],
    'error_no_access': ['Access to contacts and calendars was not granted. Sign in again and tick the permissions.',
                        'Доступ к контактам и календарям не выдан. Войдите снова и отметьте разрешения.',
                        '未授予访问通讯录和日历的权限。请重新登录并勾选权限。',
                        'No se concedió acceso a contactos ni calendarios. Vuelve a iniciar sesión y marca los permisos.'],
    'error_no_tokens': ['Google did not return the expected tokens.', 'Google не вернул ожидаемые токены.',
                        'Google 未返回预期的令牌。', 'Google no devolvió los tokens esperados.'],
    'error_sign_in_first': ['Sign in to Google first.', 'Сначала войдите в Google.', '请先登录 Google。',
                            'Primero inicia sesión en Google.'],
    'error_expired': ['Google access has expired. Sign in again.', 'Доступ к Google истёк. Войдите снова.',
                      'Google 访问已过期。请重新登录。', 'El acceso a Google ha caducado. Vuelve a iniciar sesión.'],
    'error_contact_rejected': ['This device did not accept a new contact.', 'Устройство не приняло новый контакт.',
                               '本设备未接受新联系人。', 'Este dispositivo no aceptó un contacto nuevo.'],
    'no_title': ['(no title)', '(без названия)', '（无标题）', '(sin título)'],

    # About
    'about': ['About', 'О приложении', '关于', 'Acerca de'],
    'version': ['Version %s', 'Версия %s', '版本 %s', 'Versión %s'],
    'how_it_works': ['How it works', 'Как это работает', '使用说明', 'Cómo funciona'],
    'manual_sign_in_title': ['1. Sign in', '1. Вход', '1. 登录', '1. Inicia sesión'],
    'manual_sign_in_body': [
        'In Settings, tap Sign in with Google. Google opens in your browser; after you allow access, you return here. '
        'Allow contacts, calendars or both.',
        'В настройках нажмите «Войти через Google». Google откроется в браузере; после того как вы разрешите доступ, '
        'вы вернётесь сюда. Разрешите доступ к контактам, календарям или к тому и другому.',
        '在设置中点按“使用 Google 登录”。Google 会在浏览器中打开；允许访问后，您将返回此处。可允许访问通讯录、日历或两者。',
        'En Ajustes, toca Iniciar sesión con Google. Google se abre en el navegador; después de permitir el acceso, '
        'vuelves aquí. Permite contactos, calendarios o ambos.'],
    'manual_direction_title': ['2. Choose the direction', '2. Выберите направление', '2. 选择同步方向',
                               '2. Elige la dirección'],
    'manual_direction_body': [
        'Contacts and calendars each have their own setting. Two-way copies changes in both directions. '
        'Google → this device only copies changes from Google; changes made here stay here. '
        'This device → Google only works the other way round. Off pauses syncing.',
        'У контактов и календарей своя настройка. «В обе стороны» переносит изменения в обоих направлениях. '
        '«Только Google → устройство» копирует изменения из Google, а сделанные здесь остаются здесь. '
        '«Только устройство → Google» работает наоборот. «Выключено» приостанавливает синхронизацию.',
        '通讯录和日历各有自己的设置。“双向”会在两个方向复制更改。“仅 Google → 本设备”只复制来自 Google 的更改，'
        '在此处所做的更改保留在此处。“仅本设备 → Google”则相反。“关闭”会暂停同步。',
        'Los contactos y los calendarios tienen cada uno su ajuste. En ambos sentidos copia los cambios en las dos '
        'direcciones. Solo Google → este dispositivo copia los cambios de Google; los que hagas aquí se quedan aquí. '
        'Solo este dispositivo → Google funciona al revés. Desactivado pausa la sincronización.'],
    'manual_contacts_title': ['3. Contacts', '3. Контакты', '3. 通讯录', '3. Contactos'],
    'manual_contacts_body': [
        'Names, nicknames, notes, company and job title, birthdays, phone numbers, emails, addresses and websites are '
        'synced; photos and groups are not. On the first sync, contacts that exist in both places are matched by name '
        'and phone number or email, so they are not duplicated. If the same detail was changed in both places, '
        "Google's version is kept.",
        'Синхронизируются имена, псевдонимы, заметки, организация и должность, дни рождения, телефоны, адреса '
        'электронной почты, почтовые адреса и сайты; фото и группы — нет. При первой синхронизации контакты, которые '
        'есть в обоих местах, сопоставляются по имени и телефону или почте, поэтому дубликатов не будет. Если одно и '
        'то же поле изменили в обоих местах, сохраняется вариант из Google.',
        '同步姓名、昵称、备注、公司和职位、生日、电话号码、电子邮件、地址和网站；不同步照片和群组。首次同步时，'
        '两边都有的联系人会按姓名以及电话号码或电子邮件进行匹配，因此不会重复。如果同一项在两边都被更改，将保留 Google 的版本。',
        'Se sincronizan nombres, apodos, notas, empresa y cargo, cumpleaños, teléfonos, correos, direcciones y sitios '
        'web; las fotos y los grupos no. En la primera sincronización, los contactos que existen en ambos sitios se '
        'emparejan por nombre y teléfono o correo, así que no se duplican. Si el mismo dato cambió en ambos sitios, '
        'se conserva la versión de Google.'],
    'manual_calendar_title': ['4. Calendars', '4. Календари', '4. 日历', '4. Calendarios'],
    'manual_calendar_body': [
        'Choose calendars in Settings. Each one gets its own calendar on this device, named "Name (Google)". Only events '
        'in those calendars are synced; your other calendars are not touched. Events that ended more than 90 days ago '
        'are left alone. Events you cannot change on Google, such as invitations from others or shared calendars, are '
        'copied here, but changes to them are not sent back. Guests never receive emails from this app.',
        'Выберите календари в настройках. Для каждого на устройстве создаётся свой календарь с названием '
        '«Название (Google)». Синхронизируются только события в этих календарях; остальные ваши календари не '
        'затрагиваются. События, закончившиеся более 90 дней назад, не меняются. События, которые нельзя изменить в '
        'Google (например, приглашения от других людей или общие календари), копируются сюда, но изменения в них '
        'обратно не отправляются. Гости никогда не получают писем от этого приложения.',
        '在设置中选择日历。每个日历都会在本设备上有一个名为“名称 (Google)”的日历。只同步这些日历中的日程；'
        '您的其他日历不受影响。结束超过 90 天的日程保持不变。您在 Google 中无法更改的日程（例如他人的邀请或共享日历）'
        '会复制到此处，但对它们的更改不会发回。此应用绝不会向参与者发送电子邮件。',
        'Elige los calendarios en Ajustes. Cada uno tiene su propio calendario en este dispositivo, llamado '
        '"Nombre (Google)". Solo se sincronizan los eventos de esos calendarios; los demás no se tocan. Los eventos que '
        'terminaron hace más de 90 días no se modifican. Los eventos que no puedes cambiar en Google, como invitaciones '
        'de otras personas o calendarios compartidos, se copian aquí, pero sus cambios no se envían de vuelta. Los '
        'invitados nunca reciben correos de esta aplicación.'],
    'manual_sync_title': ['5. Sync and review', '5. Синхронизация и проверка', '5. 同步和查看', '5. Sincroniza y revisa'],
    'manual_sync_body': [
        'Tap Sync now on the Contacts or Calendar tab and keep the app open until it finishes. The first sync, and any '
        'sync that would delete something, shows a summary first: nothing changes until you tap Apply. There is no '
        'automatic sync in the background yet.',
        'Нажмите «Синхронизировать» на вкладке «Контакты» или «Календарь» и не закрывайте приложение до окончания. '
        'Первая синхронизация и любая, которая что-то удалит, сначала показывает сводку: ничего не меняется, пока вы '
        'не нажмёте «Применить». Автоматической фоновой синхронизации пока нет.',
        '在“通讯录”或“日历”标签页点按“立即同步”，并保持应用打开直到完成。首次同步以及任何会删除内容的同步都会先显示摘要：'
        '在您点按“应用”之前不会做任何更改。目前还没有后台自动同步。',
        'Toca Sincronizar ahora en la pestaña Contactos o Calendario y mantén la aplicación abierta hasta que termine. '
        'La primera sincronización, y cualquiera que vaya a eliminar algo, muestra antes un resumen: nada cambia hasta '
        'que tocas Aplicar. Todavía no hay sincronización automática en segundo plano.'],
    'manual_privacy_title': ['Privacy', 'Конфиденциальность', '隐私', 'Privacidad'],
    'manual_privacy_body': [
        'The app talks only to Google: your contacts and events go directly between this device and your Google '
        "account. Your sign-in is stored encrypted on this device, and signing out removes the app's access.",
        'Приложение обменивается данными только с Google: контакты и события передаются напрямую между этим '
        'устройством и вашим аккаунтом Google. Данные входа хранятся на устройстве в зашифрованном виде, а выход '
        'отзывает доступ приложения.',
        '本应用只与 Google 通信：您的联系人和日程直接在本设备与您的 Google 账号之间传输。登录信息以加密形式保存在本设备上，'
        '退出登录会撤销应用的访问权限。',
        'La aplicación solo se comunica con Google: tus contactos y eventos van directamente entre este dispositivo y '
        'tu cuenta de Google. Tu inicio de sesión se guarda cifrado en este dispositivo, y al cerrar sesión se retira '
        'el acceso de la aplicación.'],
    'manual_tip_title': ['Tip', 'Совет', '提示', 'Consejo'],
    'manual_tip_body': [
        'Before the first sync, export your contacts from contacts.google.com as a backup.',
        'Перед первой синхронизацией экспортируйте контакты на contacts.google.com, чтобы сохранить резервную копию.',
        '首次同步前，请在 contacts.google.com 导出联系人作为备份。',
        'Antes de la primera sincronización, exporta tus contactos desde contacts.google.com como copia de seguridad.'],
}


def placeholders(text):
    return sorted(re.findall(r'%[sd]', text))


def write(base_dir, table):
    for i, lang in enumerate(LANGS):
        for key, values in table.items():
            assert len(values) == len(LANGS), f'{key}: needs {len(LANGS)} languages'
            assert placeholders(values[i]) == placeholders(values[0]), f'{key} [{lang}]: placeholders differ'
        folder = os.path.join(base_dir, lang, 'element')
        os.makedirs(folder, exist_ok=True)
        strings = [{'name': k, 'value': v[i]} for k, v in table.items()]
        with open(os.path.join(folder, 'string.json'), 'w', encoding='utf-8') as f:
            json.dump({'string': strings}, f, ensure_ascii=False, indent=2)
            f.write('\n')


write(os.path.join(ROOT, 'products', 'default', 'src', 'main', 'resources'), T)
write(os.path.join(ROOT, 'AppScope', 'resources'), APP)
print(f'{len(T)} texts in {len(LANGS)} languages')
