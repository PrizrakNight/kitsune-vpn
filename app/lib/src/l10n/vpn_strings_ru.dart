import 'vpn_strings.dart';

class RuVpnStrings extends VpnStrings {
  const RuVpnStrings();

  @override
  List<String> get byteUnits => const ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ'];

  @override
  String autoUpdate(int hours) => hours == 0 ? 'Обновлять автоматически' : 'Не обновлять каждые $hours ч';

  @override
  String get connect => 'Подключить';

  @override
  String get disconnect => 'Отключить';

  @override
  String get phaseOff => 'Не подключено';

  @override
  String get phaseConnecting => 'Подключаемся…';

  @override
  String get phaseConnected => 'Защищено';

  @override
  String get phaseReconnecting => 'Восстанавливаем связь…';

  @override
  String get phaseOffline => 'Нет сети';

  @override
  String get phaseFailed => 'Не удалось подключиться';

  @override
  String get offHint => 'Трафик идёт напрямую';

  @override
  String get connectingHint => 'Проверяем, что сервер отвечает';

  @override
  String get offlineHint => 'VPN вернётся вместе с сетью';

  @override
  String get trafficHeld => 'Трафик придержан, мимо VPN ничего не утекает';

  @override
  String get download => 'Загрузка';

  @override
  String get upload => 'Отдача';

  @override
  String get ads => 'Реклама';

  @override
  String get change => 'Сменить';

  @override
  String get add => 'Добавить';

  @override
  String get noProfiles => 'VPN пока нет';

  @override
  String get noProfilesHint => 'Установите сервер или добавьте конфиг';

  @override
  String onReserve(String name) =>
      'Работает запасной VPN: «$name» не отвечал или стал медленным. Вернёмся, когда он будет стабилен.';

  @override
  String modeTitle(String mode) => 'Режим: $mode';

  @override
  String get modeSmart => 'Smart';

  @override
  String get modeSmartRecommended => 'Smart — рекомендуем';

  @override
  String get modeSmartText => 'Российские сайты и сервисы напрямую, всё остальное через VPN.';

  @override
  String get modeAll => 'Весь трафик';

  @override
  String get modeAllText => 'Всё через VPN, кроме приложений ниже.';

  @override
  String get modeApps => 'Только выбранные приложения';

  @override
  String get modeAppsText => 'Через VPN идут только отмеченные приложения, остальное напрямую.';

  @override
  String smartSummary(int apps) => 'Российские сайты напрямую · приложений в обход: $apps';

  @override
  String allSummary(int apps) => 'Всё через VPN · приложений в обход: $apps';

  @override
  String appsSummary(int apps) => 'Приложений через VPN: $apps';

  @override
  String milliseconds(int value) => '$value мс';

  @override
  String get noResponse => 'не отвечает';

  @override
  String megabits(String value) => '$value Мбит/с';

  @override
  String kilobits(String value) => '$value кбит/с';

  @override
  String get connection => 'Соединение';

  @override
  String get downloaded => 'Скачано';

  @override
  String get uploaded => 'Отдано';

  @override
  String get server => 'Сервер';

  @override
  String get protocol => 'Протокол';

  @override
  String get looksLike => 'Похож на';

  @override
  String get yourAddress => 'Ваш IP для сайтов';

  @override
  String get dns => 'DNS';

  @override
  String get dnsInTunnel => 'Через туннель, зашифрован';

  @override
  String get reserve => 'Резерв';

  @override
  String get noReserve => 'Пока никто не ответил';

  @override
  String get whatHappened => 'Что происходило';

  @override
  String returnTo(String name) => 'Вернуться на $name';

  @override
  String eventOutage(String name) => 'Прежний VPN перестал отвечать, перешли на $name';

  @override
  String eventSlow(String name) => 'Прежний VPN стал медленным, перешли на $name';

  @override
  String eventReturn(String name) => 'Вернулись на $name';

  @override
  String eventReconnect(String name) => '$name не отвечает, подключаемся заново';

  @override
  String eventSelected(String name) => 'Переключились на $name';

  @override
  String eventConnected(String name) => 'Подключено: $name';

  @override
  String eventLost(String name) => 'Потеряна связь с $name';

  @override
  String get eventOffline => 'У телефона нет сети';

  @override
  String get usage => 'Расход трафика';

  @override
  String usagePeriod(int days) => 'Последние $days дней';

  @override
  String get byServer => 'По серверам';

  @override
  String get byDay => 'По дням';

  @override
  String get noUsage => 'Пока пусто. Подключитесь, и трафик будет считаться здесь.';

  @override
  String get clearUsage => 'Очистить историю трафика?';

  @override
  String get clear => 'Очистить';

  @override
  String get removedServer => 'Удалённый сервер';

  @override
  String get profiles => 'VPN';

  @override
  String get machines => 'Мои VPS';

  @override
  String get swapOn =>
      'Если основной VPN отвалится или станет медленным, Kitsune перейдёт на самый быстрый из отмеченных.';

  @override
  String get swapOff => 'Выключен: при сбое Kitsune останется на основном VPN.';

  @override
  String poolCount(int checked, int total) => 'Отмечено для Swap: $checked из $total';

  @override
  String get measure => 'Проверить задержку';

  @override
  String get measureTcp => 'Проверить задержку (TCP)';

  @override
  String get sortByLatency => 'Сортировать по задержке';

  @override
  String get removeDuplicates => 'Убрать дубликаты';

  @override
  String get removeUnreachable => 'Удалить те, что не отвечают';

  @override
  String removed(int count) => 'Удалено: $count';

  @override
  String get search => 'Поиск';

  @override
  String get listHint =>
      'Нажмите на строку, чтобы сделать VPN основным. Галочкой отметьте те, на которые Kitsune может переключиться сам.';

  @override
  String get noProfilesText => 'Когда сервер будет установлен, его VPN появится здесь. Можно добавить и чужой конфиг.';

  @override
  String get primary => 'Основной';

  @override
  String get standby => 'Запасной';

  @override
  String inSwap(String name) => '$name в списке Swap';

  @override
  String profileCount(int count) => 'VPN: $count';

  @override
  String until(String date) => 'до $date';

  @override
  String get refresh => 'Обновить';

  @override
  String get rename => 'Переименовать';

  @override
  String updated(int count) => 'Обновлено, VPN: $count';

  @override
  String deleteQuestion(String name) => 'Удалить «$name»?';

  @override
  String get addConfig => 'Добавить конфиг';

  @override
  String get haveConfig => 'У меня уже есть конфиг';

  @override
  String get importHint =>
      'Ссылка vless://, hysteria2://, vmess://, trojan://, ss://, wireguard://, подписка или конфиг Xray.';

  @override
  String get paste => 'Вставить';

  @override
  String get scan => 'Сканировать QR';

  @override
  String get fromImage => 'QR с картинки';

  @override
  String get fromFile => 'Файл';

  @override
  String get linkOrConfig => 'Ссылка или конфиг';

  @override
  String get notRecognized => 'Не похоже на ссылку или конфиг VPN.';

  @override
  String get httpsOnly =>
      'Подписки работают только по https:// — по http:// ваши конфиги может прочитать или подменить кто угодно по пути.';

  @override
  String get isSubscription => 'Это подписка. Kitsune загрузит список и будет его обновлять.';

  @override
  String found(int count, int skipped) => 'Найдено VPN: $count, не распознано: $skipped';

  @override
  String get name => 'Название';

  @override
  String get foreignWarning =>
      'Если это чужой сервер, его владелец может видеть, к каким сайтам вы подключаетесь. Проверить его защиту Kitsune не может.';

  @override
  String get addAndConnect => 'Добавить и подключиться';

  @override
  String get onlyAdd => 'Только добавить';

  @override
  String get enterByHand => 'Ввести вручную';

  @override
  String get nothingRead => 'Ничего не прочитано';

  @override
  String added(int count) => 'Добавлено: $count';

  @override
  String get address => 'Адрес';

  @override
  String get latency => 'Задержка';

  @override
  String get latencyHint => 'Нажмите, чтобы измерить запрос через этот сервер';

  @override
  String get useInSwap => 'Участвует в Swap';

  @override
  String get useInSwapHint => 'Kitsune может перейти сюда при сбое основного VPN';

  @override
  String get via => 'Подключаться через';

  @override
  String get viaHint => 'Цепочка: этот сервер увидит не вас, а другой сервер';

  @override
  String get directly => 'Напрямую';

  @override
  String get link => 'Ссылка';

  @override
  String get copyFullConfig => 'Скопировать конфиг Xray';

  @override
  String get ownProfile => 'Этот VPN принадлежит вашему серверу и меняется вместе с ним.';

  @override
  String get edit => 'Изменить';

  @override
  String get newProfile => 'Новый VPN';

  @override
  String get port => 'Порт';

  @override
  String get password => 'Пароль';

  @override
  String get user => 'Имя пользователя';

  @override
  String get cipher => 'Шифр';

  @override
  String get transport => 'Транспорт';

  @override
  String get security => 'Защита';

  @override
  String get none => 'Нет';

  @override
  String get path => 'Путь';

  @override
  String get privateKey => 'Приватный ключ';

  @override
  String get publicKey => 'Публичный ключ';

  @override
  String get localAddress => 'Локальный адрес';

  @override
  String get obfsPassword => 'Пароль обфускации';

  @override
  String get portRange => 'Порты для смены';

  @override
  String get upMbps => 'Лимит отдачи, Мбит/с';

  @override
  String get downMbps => 'Лимит загрузки, Мбит/с';

  @override
  String get certPin => 'SHA-256 сертификата';

  @override
  String get certName => 'Имя в сертификате';

  @override
  String get routing => 'Маршрутизация и приложения';

  @override
  String get whatGoesThrough => 'Что идёт через VPN';

  @override
  String get rules => 'Мои правила';

  @override
  String get rulesHint => 'Для отдельных сайтов, адресов и портов';

  @override
  String get appsPastVpn => 'Приложения в обход VPN';

  @override
  String get appsThroughVpn => 'Приложения через VPN';

  @override
  String get searchApps => 'Поиск приложений';

  @override
  String get systemApps => 'Показывать системные';

  @override
  String get throughVpn => 'Через VPN';

  @override
  String get pastVpn => 'Напрямую';

  @override
  String get block => 'Блок';

  @override
  String get appsHint => 'Банки и госсервисы часто не пускают зарубежные адреса, поэтому их удобно держать в обход.';

  @override
  String get noRules => 'Правил пока нет. Они проверяются сверху вниз, раньше режима; срабатывает первое подходящее.';

  @override
  String get addRule => 'Добавить правило';

  @override
  String get domains => 'Сайты, по одному в строке';

  @override
  String get ips => 'IP-адреса, по одному в строке';

  @override
  String get ruleHint => 'Должны совпасть все заполненные поля. Работают и списки, например geosite:google и geoip:ru.';

  @override
  String get settings => 'Настройки';

  @override
  String get protection => 'Защита';

  @override
  String get killSwitchText => 'Если VPN не поднялся или потерял сервер, интернет остановится, а не пойдёт напрямую.';

  @override
  String get blockIpv6 => 'Блокировать IPv6';

  @override
  String get blockIpv6Text => 'Чтобы адрес не утёк, пока сервер работает по IPv4.';

  @override
  String get blockAds => 'Блокировать рекламу и трекеры';

  @override
  String get blockAdsText => 'Прямо на телефоне, до туннеля.';

  @override
  String get alwaysOn => 'Постоянный VPN в Android';

  @override
  String get alwaysOnText => 'Откроет системные настройки. «Блокировать без VPN» там — самая строгая защита.';

  @override
  String get automation => 'Автоматика';

  @override
  String get swapSettingText => 'Переходить на отмеченный VPN при сбое основного и обратно.';

  @override
  String get startOnBoot => 'Подключаться при включении';

  @override
  String get startOnBootText => 'VPN поднимется сам после перезагрузки телефона.';

  @override
  String get battery => 'Работа в фоне';

  @override
  String get batteryText => 'Разрешите Kitsune не экономить батарею, иначе некоторые телефоны остановят VPN.';

  @override
  String get showSpeed => 'Скорость в уведомлении';

  @override
  String get showSpeedText => 'Показывает загрузку и отдачу в шторке.';

  @override
  String get more => 'Ещё';

  @override
  String get advanced => 'Дополнительно';

  @override
  String get logs => 'Журнал';

  @override
  String get backup => 'Резервная копия';

  @override
  String get saveBackup => 'Сохранить в файл';

  @override
  String get saveBackupText => 'Ваши VPN и настройки. В файле ключи доступа: не делитесь им.';

  @override
  String get restoreBackup => 'Восстановить из файла';

  @override
  String get restoreQuestion => 'Заменить текущие VPN и настройки теми, что в файле?';

  @override
  String get replace => 'Заменить';

  @override
  String get saved => 'Сохранено';

  @override
  String get verboseLog => 'Подробный журнал';

  @override
  String get verboseLogText => 'Для поиска проблем. Содержит адреса посещённых сайтов.';

  @override
  String get noLogs => 'Журнал пуст. Он хранится только в памяти, пока VPN включён.';

  @override
  String get remoteDns => 'DNS через VPN';

  @override
  String get directDns => 'DNS для прямых сайтов';

  @override
  String get hosts => 'Постоянные адреса (hosts)';

  @override
  String get fakeDnsText => 'Ускоряет соединения, но не все приложения с ним работают.';

  @override
  String get traffic => 'Трафик';

  @override
  String get fragment => 'Дробить рукопожатие';

  @override
  String get fragmentText => 'Помогает, когда соединение режут по имени сайта.';

  @override
  String get fragmentPackets => 'Пакеты';

  @override
  String get fragmentLength => 'Длина куска';

  @override
  String get fragmentInterval => 'Пауза, мс';

  @override
  String get sniffing => 'Распознавать сайты';

  @override
  String get sniffingText => 'Нужно для правил по сайтам и блокировки рекламы.';

  @override
  String get probeUrl => 'Адрес для проверки связи';

  @override
  String get localProxy => 'Локальный прокси';

  @override
  String get localProxyText =>
      'SOCKS и HTTP на этом телефоне. Другие приложения могут его заметить, поэтому без нужды не включайте.';

  @override
  String get proxyOnly => 'Только прокси';

  @override
  String get proxyOnlyText => 'Не забирать трафик телефона, только открыть прокси.';

  @override
  String get shareLan => 'Раздать в локальную сеть';

  @override
  String get shareLanText => 'Устройства в той же Wi-Fi смогут ходить через VPN этого телефона.';

  @override
  String get proxyLogin => 'Логин для прокси';

  @override
  String get lists => 'Списки сайтов и адресов';

  @override
  String get updateLists => 'Обновить списки';

  @override
  String get updateListsText =>
      'На них держатся режим Smart и блокировка рекламы. Начнут работать со следующего подключения.';

  @override
  String get listsUpdated => 'Списки обновлены';

  @override
  String get advancedHint => 'Значения по умолчанию подходят почти всем. Меняйте, только если знаете зачем.';

  @override
  String get errorNoProfiles => 'Сначала добавьте VPN.';

  @override
  String get errorNotPrepared =>
      'Android не разрешил Kitsune включить VPN. Согласитесь в системном окне, а если оно не появляется, отключите «Постоянный VPN» у другого приложения.';

  @override
  String get errorUnavailable => 'Эта функция недоступна на устройстве.';

  @override
  String get errorNeedsPin =>
      'Ссылка отключает проверку сертификата, это небезопасно. Попросите у владельца сервера SHA-256 сертификата и впишите его при редактировании.';

  @override
  String get errorUnprotected => 'Этот конфиг не шифрует соединение с сервером, поэтому использовать его нельзя.';

  @override
  String get errorUnreadable => 'Не удалось это прочитать. Проверьте текст и попробуйте снова.';

  @override
  String get errorDownload => 'Не удалось скачать. Проверьте адрес и подключение.';

  @override
  String get finishSetup => 'Завершить установку';

  @override
  String get setupNeeded => 'VPN на вашем сервере ещё не установлен';

  @override
  String get connectHere => 'Подключиться';

  @override
  String get openVpn => 'VPN включён · открыть';

  @override
  String get noServersTitle => 'Заведите свой сервер';

  @override
  String get noServersText =>
      'Им пользуетесь только вы: никто не видит, куда вы заходите, адрес не делят с посторонними, а Kitsune сам всё установит и проследит за защитой.';

  @override
  String get everythingSummary => 'Всё через VPN';

  @override
  String seconds(String value) => '$value с';
}
