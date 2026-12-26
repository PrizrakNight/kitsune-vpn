import '../services/connection_probe.dart';
import 'app_strings.dart';
import 'vpn_strings.dart';
import 'vpn_strings_ru.dart';

/// Russian strings.
class RuStrings extends AppStrings {
  const RuStrings();

  @override
  VpnStrings get vpn => const RuVpnStrings();

  static String _plural(int n, String one, String few, String many) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
    return many;
  }

  @override
  String get tagline => 'Меняйте облик. Не оставляйте следов.';
  @override
  String get cancel => 'Отмена';
  @override
  String get save => 'Сохранить';
  @override
  String get done => 'Готово';
  @override
  String get retry => 'Повторить';
  @override
  String get skip => 'Пропустить';
  @override
  String get next => 'Далее';
  @override
  String get close => 'Закрыть';
  @override
  String get copy => 'Копировать';
  @override
  String get copied => 'Скопировано';
  @override
  String get delete => 'Удалить';
  @override
  String get notSet => 'Не задан';
  @override
  String get auto => 'Авто';
  @override
  String get always => 'Всегда';
  @override
  String get unknownError => 'Что-то пошло не так.';

  @override
  String get onboardingTitle => 'Свой VPN\nза 3 минуты';
  @override
  String get onboardingSubtitle =>
      'Kitsune установит VPN на ваш сервер и сам подключит к нему телефон.';
  @override
  String get featureOwnServerTitle => 'Свой сервер или готовый конфиг';
  @override
  String get featureOwnServerText => 'Подойдёт любой VPS, ссылка или подписка';
  @override
  String get featureNoLogsTitle => 'Без логов';
  @override
  String get featureNoLogsText => 'На вашем сервере журнал посещений выключен';
  @override
  String get featureKeysTitle => 'Ключи остаются у вас';
  @override
  String get featureKeysText => 'Пароль — один раз, дальше только ключ';
  @override
  String get addFirstServer => 'Добавить первый сервер';
  @override
  String get whichVps => 'Какой VPS выбрать?';
  @override
  String get vpsTipsTitle => 'Как выбрать VPS';
  @override
  List<String> get vpsTips => const [
    'Debian 12 или Ubuntu 24.04, 1 vCPU и 1 ГБ RAM достаточно.',
    'Локация поближе, с низким пингом: Нидерланды, Финляндия, Германия, Швеция.',
    'Небольшие хостеры блокируют реже, чем подсети крупных облаков.',
    'Дешёвый собственный домен сильно усиливает маскировку.',
  ];

  @override
  String get privacy => 'Приватность';
  @override
  String serverCount(int count) => '$count ${_plural(count, 'сервер', 'сервера', 'серверов')}';
  @override
  String serverSummary(int ready, int pending) =>
      pending == 0 ? 'Готово: $ready' : 'Готово: $ready · требуют внимания: $pending';
  @override
  String get chipNoLogs => 'Без логов';
  @override
  String get chipDoh => 'DNS через DoH';
  @override
  String get chipKeysLocal => 'Ключи только на телефоне';
  @override
  String get servers => 'Серверы';
  @override
  String get addServer => 'Добавить сервер';
  @override
  String get showAddresses => 'Показать IP-адреса';
  @override
  String get hideAddresses => 'Скрыть IP-адреса';
  @override
  String get statusReady => 'Работает';
  @override
  String get statusInstalling => 'Настраивается';
  @override
  String get statusNotInstalled => 'Не настроен';
  @override
  String get statusFailed => 'Требует внимания';
  @override
  String get open => 'Открыть';
  @override
  String get copyConfig => 'Копировать конфиг';
  @override
  String get continueSetup => 'Продолжить настройку';
  @override
  String securityScore(int score) => 'Защита $score';

  @override
  String get newServer => 'Новый сервер';
  @override
  String get stepAccess => 'Шаг 1 из 2 · Доступ к VPS';
  @override
  String get hostLabel => 'IP-адрес или домен';
  @override
  String get portLabel => 'SSH-порт';
  @override
  String get userLabel => 'Пользователь';
  @override
  String get signInMethod => 'Способ входа';
  @override
  String get methodPassword => 'Пароль';
  @override
  String get methodKey => 'SSH-ключ';
  @override
  String get passwordLabel => 'Пароль';
  @override
  String get passwordNote =>
      'Пароль нужен один раз и нигде не сохраняется. Kitsune создаст ключ ed25519, установит его на сервер и дальше будет входить по нему.';
  @override
  String get privateKeyLabel => 'Приватный ключ';
  @override
  String get privateKeyHint => '-----BEGIN OPENSSH PRIVATE KEY-----';
  @override
  String get pasteFromClipboard => 'Вставить из буфера';
  @override
  String get passphraseLabel => 'Пароль ключа (если есть)';
  @override
  String get keyNote => 'Ключ хранится в зашифрованном хранилище телефона и никуда не передаётся.';
  @override
  String get checkAndContinue => 'Проверить и продолжить';
  @override
  String get connecting => 'Подключаемся к серверу…';
  @override
  String get installingAccessKey => 'Устанавливаем ключ доступа…';
  @override
  String get verifyingKey => 'Проверяем вход по ключу…';
  @override
  String get fieldRequired => 'Обязательное поле';
  @override
  String get invalidPort => 'Порт от 1 до 65535';

  @override
  String get errNoNetwork => 'На телефоне нет интернета. Проверьте Wi-Fi или мобильные данные.';
  @override
  String get errHostNotFound => 'Сервер не найден: адрес не существует. Проверьте, нет ли опечатки.';
  @override
  String get errRefused =>
      'Сервер работает, но отклоняет SSH-подключения на этом порту. Проверьте номер порта, или SSH на сервере не запущен.';
  @override
  String get errSshBlocked =>
      'Сервер работает, но его SSH-порт не отвечает. Скорее всего, мешает файрвол или временный бан вашего IP в fail2ban после неудачных входов. Попробуйте другую сеть или подождите 30 минут.';
  @override
  String get errNoBanner =>
      'Сервер принимает соединение, но SSH не отвечает. Скорее всего, сервер перегружен, у него кончилась память или он завис. Подождите несколько минут; если не поможет, перезагрузите его из панели хостинга.';
  @override
  String get errSshRefused =>
      'Сервер принимает соединение, но SSH закрывает его без ответа. Начиная с OpenSSH 9.8, SSH временно не пускает адрес после нескольких прерванных или неудачных входов — до 10 минут, и каждая новая попытка продлевает блокировку. Подождите около 10 минут, ничего не повторяя; также сервер может быть перегружен.';
  @override
  String get errPasswordRejected =>
      'Сервер отклонил пароль. Проверьте пароль и имя пользователя; также вход по паролю может быть отключён на сервере.';
  @override
  String get errCommandTimeout => 'Сервер слишком долго не отвечал на команду — возможно, он перегружен.';
  @override
  String get errUnreachable =>
      'Сервер не отвечает ни на одном порту: он выключен, завис или указан неверный IP. Проверьте сервер в панели хостера.';
  @override
  String get errTimeout =>
      'SSH начал отвечать, но не завершил вход — сервер, вероятно, перегружен. Подождите несколько минут и повторите.';
  @override
  String get errAuthFailed =>
      'Сервер не принял ключ этого телефона: ключ удалён с сервера или неверное имя пользователя.';
  @override
  String get errKeyInvalid => 'Не удалось прочитать приватный ключ. Проверьте текст и пароль ключа.';
  @override
  String get errHostKeyChanged =>
      'Сервер изменил свою подпись с прошлого подключения. Если вы его не переустанавливали, соединение может перехватываться.';
  @override
  String get errNeedsRoot => 'Нужны права root: войдите под root или пользователем с sudo без пароля.';
  @override
  String get errKeyRejected =>
      'Ключ установлен, но сервер его не принимает. Проверьте, что вход по ключам включён в sshd.';
  @override
  String get errConnectionLost => 'Связь оборвалась. Kitsune переподключится, когда сервер снова ответит.';

  @override
  String get options => 'Параметры';
  @override
  String get stepOptions => 'Шаг 2 из 2';
  @override
  String get recommendedBanner => 'Рекомендуемые настройки уже выбраны. Можно сразу нажать «Установить».';
  @override
  String get sectionCamouflage => 'Маскировка';
  @override
  String get ownDomain => 'Свой домен';
  @override
  String get ownDomainHint => 'Сильнее всего: VPN выглядит как ваш сайт';
  @override
  String get domainLabel => 'Домен';
  @override
  String get emailLabel => 'Email для Let\'s Encrypt (необязательно)';
  @override
  String get domainDialogNote => 'Создайте A-запись на IP сервера. В Cloudflare — без проксирования (серое облако).';
  @override
  String get camouflageSite => 'Сайт для маскировки';
  @override
  String get camouflageSiteHint => 'Подберём быстрый сайт с TLS 1.3';
  @override
  String get camouflageDialogNote => 'Оставьте пустым для автоподбора. Сайт должен поддерживать TLS 1.3 и HTTP/2.';
  @override
  String get sectionProtocols => 'Протоколы';
  @override
  String get protocolMain => 'VLESS + XHTTP + REALITY';
  @override
  String get protocolMainHint => 'Основной · TCP 443';
  @override
  String get hysteria => 'Hysteria2';
  @override
  String get hysteriaHint => 'Резервный · UDP 443';
  @override
  String get obfuscation => 'Обфускация Salamander';
  @override
  String get obfuscationHint => 'Если провайдер режет QUIC';
  @override
  String get sectionProtection => 'Защита и приватность';
  @override
  String get firewall => 'Файрвол';
  @override
  String get firewallHint => 'Открыты только SSH и VPN';
  @override
  String get adblock => 'Блокировка рекламы';
  @override
  String get adblockHint => 'Реклама и трекеры режутся на сервере';
  @override
  String get keyOnly => 'Только вход по ключу';
  @override
  String get keyOnlyHint => 'Пароль SSH будет отключён';
  @override
  String get sectionChecks => 'Проверка после установки';
  @override
  String get testSites => 'Сайты, которые не открываются';
  @override
  String get testSitesHint => 'Проверим их через туннель';
  @override
  String get testSitesDialogNote => 'Через запятую, например: example.com, site.org';
  @override
  String get installVpn => 'Установить VPN';

  @override
  String get installing => 'Установка';
  @override
  String stepOf(int index, int total) => 'Шаг $index из $total';
  @override
  String get minimizeNote => 'Можно уйти с экрана: установка продолжится на сервере.';
  @override
  String get detailedLog => 'Подробный лог';
  @override
  String get minimize => 'Свернуть';
  @override
  String get stepFailed => 'Шаг не выполнен';
  @override
  String stepsSaved(int count) => 'Готово и сохранено шагов: $count. Повтор займёт несколько секунд.';
  @override
  String get retryStep => 'Повторить шаг';
  @override
  String get skipStep => 'Пропустить';
  @override
  String get fullLog => 'Весь лог';
  @override
  String get optionalStep => 'Необязательный шаг, можно пропустить';
  @override
  String get reconnecting => 'Переподключаемся…';
  @override
  String get stepTakesLong => 'Этот шаг идёт дольше обычного. Он может ещё завершиться, а может, сервер завис.';
  @override
  String get restartInstall => 'Перезапустить установку';
  @override
  String get restartInstallConfirm => 'Все шаги выполнятся заново с самого начала. Ключи и конфиги сохранятся.';
  @override
  String connectStage(ConnectStage stage) => switch (stage) {
    ConnectStage.resolve => 'Ищем сервер…',
    ConnectStage.tcp => 'Открываем соединение…',
    ConnectStage.banner => 'Ждём ответа SSH…',
    ConnectStage.handshake => 'Обмениваемся ключами шифрования…',
    ConnectStage.auth => 'Входим по ключу…',
    ConnectStage.ready => 'Подключено',
  };
  @override
  String connectStageName(ConnectStage stage) => switch (stage) {
    ConnectStage.resolve => 'Поиск адреса',
    ConnectStage.tcp => 'Соединение с портом',
    ConnectStage.banner => 'Ответ SSH',
    ConnectStage.handshake => 'Обмен ключами',
    ConnectStage.auth => 'Вход',
    ConnectStage.ready => 'Готово',
  };
  @override
  String get retryingAutomatically => 'Kitsune повторит попытку автоматически.';
  @override
  String retryingNow(String stage) => 'Пробуем снова: $stage';
  @override
  String get waitingForInstaller => 'Подключено. Ждём данных от установщика…';
  @override
  String get details => 'Подробнее';
  @override
  String get diagnostics => 'Диагностика';
  @override
  String get diagnosticsNote => 'Каждый этап подключения к серверу и сколько он занял.';
  @override
  String get installerStopped => 'Установщик остановился, не закончив. Запустите снова: пройденные шаги сохранятся.';
  @override
  String get connectionLostTitle => 'Связь потеряна';
  @override
  String get connectionLostText => 'Установка продолжается на сервере. Переподключаемся автоматически…';

  @override
  Map<String, String> get stepTitles => const {
    'step_preflight': 'Проверка сервера',
    'step_packages': 'Системные пакеты',
    'step_network': 'Сеть · BBR · DNS через DoH',
    'step_xray_install': 'Установка Xray-core',
    'step_secrets': 'Ключи и маскировка',
    'step_site': 'Сайт-маскировка и сертификат',
    'step_xray_config': 'Конфигурация Xray',
    'step_hysteria': 'Резервный Hysteria2',
    'step_firewall': 'Файрвол',
    'step_hardening': 'Защита SSH и автообновления',
    'step_links': 'Конфиги для устройств',
    'step_verify': 'Проверка туннелей',
  };

  @override
  Map<String, String> get noteTemplates => const {
    'geodata_updated': 'Списки обновлены (реклама, страны)',
    'geodata_stale': 'Не удалось обновить списки; используются встроенные в Xray',
    'os_unknown': 'Не удалось определить операционную систему.',
    'os_unsupported': 'Нужен Debian или Ubuntu, а на сервере: {os}.',
    'arch_unsupported': 'Архитектура процессора не поддерживается: {arch}.',
    'no_public_ip': 'Не удалось определить публичный IPv4.',
    'dns_mismatch': 'A-запись {domain} указывает на {resolved}, а должна на {ip}. Исправьте DNS (в Cloudflare без проксирования), подождите пару минут и повторите.',
    'xray_install_failed': 'Xray не установился.',
    'x25519_failed': 'Не удалось создать ключи REALITY.',
    'no_sni_candidates': 'Ни один сайт для маскировки не ответил по TLS 1.3. Укажите сайт вручную.',
    'cert_failed': 'Let\'s Encrypt не выдал сертификат. Проверьте, что порт 80/tcp открыт у хостера, и повторите.',
    'nginx_config': 'nginx отверг конфигурацию.',
    'xray_config_rejected': 'Xray отверг сгенерированный конфиг.',
    'port_busy': 'Порт {port}/{proto} занят процессом «{process}». Остановите его и повторите.',
    'xray_not_running': 'Xray не запустился.',
    'hy_install_failed': 'Hysteria2 не установилась.',
    'download_failed': 'Не удалось скачать {url}. Проверьте доступ сервера в интернет.',
    'checksum_mismatch': 'Файл с {url} не прошёл проверку целостности и не использован.',
    'hy_user_missing': 'Установщик Hysteria2 не создал служебного пользователя.',
    'hy_not_running': 'Hysteria2 не запустилась.',
    'client_config_rejected': 'Xray отверг сгенерированный клиентский конфиг. Причина — в логе шага.',
    'tunnel_failed': 'Основной туннель не прошёл проверку.',
    'xui_detected': 'Работает панель x-ui, она может занимать порт {port}.',
    'sni_unreachable': '{sni} не ответил по TLS 1.3 — REALITY с ним может не работать.',
    'no_domain': 'Без своего домена маскировка слабее.',
    'fail2ban_failed': 'fail2ban не запустился (не критично).',
    'sshd_test_failed': 'sshd отверг изменение, вход по паролю оставлен.',
    'no_sshd_include': 'В sshd_config нет каталога настроек, вход по паролю оставлен.',
    'resources': 'Ядер: {cpus}, память: {ram_mb} МБ, подкачка: {swap_mb} МБ, свободно на диске: {disk_free_mb} МБ',
    'os_too_old': 'Слишком старая система: {os}. Нужен Debian 11+ или Ubuntu 20.04+.',
    'container_vps': 'Этот VPS — контейнер {virt}: файрвол и TCP BBR могут не работать. Лучше VPS на KVM.',
    'disk_full': 'Свободно всего {disk_free_mb} МБ на диске, а нужно хотя бы 1,2 ГБ.',
    'ram_too_low': 'У сервера {ram_mb} МБ памяти, а нужно хотя бы 512 МБ.',
    'ram_low': 'Всего {ram_mb} МБ памяти: установка пойдёт медленнее обычного.',
    'cpu_throttled': 'Хостинг сейчас даёт серверу только часть ядра процессора (забирает {steal}%). Установка может занять 10–20 минут, Kitsune дождётся.',
    'swap_added': 'Добавлен файл подкачки на 1 ГБ, чтобы серверу хватило памяти.',
    'apt_busy': 'Система всё ещё ставит свои обновления; продолжаем установку.',
    'apt_waited': 'Ждали {seconds} с, пока система закончит свои обновления.',
    'ssh_penalties_off': 'Блокировки подключений в OpenSSH отключены; SSH защищает fail2ban.',
    'ip': 'Публичный IP: {ip}',
    'keys_new': 'Созданы новые ключи REALITY',
    'keys_reused': 'Ключи сохранены, ссылки не изменятся',
    'sni_auto': 'Маскировка под: {sni}',
    'sni_manual': 'Маскировка под: {sni}',
    'sni_self_steal': 'Маскировка: ваш сайт {domain}',
    'adblock_on': 'Блокировка рекламы включена',
  };

  @override
  String get clients => 'Конфиги';
  @override
  String get addClient => 'Добавить конфиг';
  @override
  String get noClients => 'Конфигов нет. Добавьте конфиг, чтобы подключить устройство.';
  @override
  String get clientNameLabel => 'Название';
  @override
  String get clientNameHint => 'Например, телефон мамы';
  @override
  String get clientNameInvalid => 'От 1 до 40 символов';
  @override
  String get validity => 'Срок действия';
  @override
  String get validityNever => 'Бессрочно';
  @override
  String get validityDay => '1 день';
  @override
  String get validity3Days => '3 дня';
  @override
  String get validity30Days => '30 дней';
  @override
  String get validityCustom => 'Своя дата';
  @override
  String get create => 'Создать';
  @override
  String get expired => 'Истёк';
  @override
  String get pasteHint => 'Импортируйте в любое приложение с поддержкой Xray: из буфера обмена или по QR-коду.';
  @override
  String get revoke => 'Отозвать';
  @override
  String get revoked => 'Конфиг отозван';
  @override
  String get errNameTaken => 'Конфиг с таким названием уже есть.';
  @override
  String get errServerBusy => 'Сервер занят другим изменением. Попробуйте через минуту.';
  @override
  String get addDevice => 'Добавить устройство';
  @override
  String get addDeviceNote =>
      'Вставьте код доступа, который показал Kitsune на другом телефоне. Тот телефон сможет управлять этим сервером.';
  @override
  String get accessCode => 'Код доступа';
  @override
  String get accessCodeInvalid => 'Это не код доступа Kitsune.';
  @override
  String get deviceAdded => 'Устройство добавлено. Нажмите «Подключиться» на другом телефоне.';
  @override
  String get serverAdopted => 'Сервер уже настроен, поэтому добавлен без установки.';
  @override
  String get methodOtherPhone => 'Другой телефон';
  @override
  String get otherPhoneNote =>
      'Kitsune создаст ключ для этого телефона. На телефоне, который уже управляет сервером, откройте сервер, нажмите ⋮ → «Добавить устройство» и вставьте код.';
  @override
  String get getAccessCode => 'Получить код доступа';
  @override
  String get accessCodeReady => 'Код доступа этого телефона';
  @override
  String get share => 'Поделиться';
  @override
  String get connect => 'Подключиться';
  @override
  String get firstClientName => 'Основной';
  @override
  String validUntil(String date) => 'До $date';
  @override
  String revokeConfirm(String name) => '«$name» сразу потеряет доступ. Отменить это нельзя.';
  @override
  String get configFormat => 'Формат конфига';
  @override
  String get formatSmart => 'Smart';
  @override
  String get formatFull => 'Full';
  @override
  String get formatLink => 'Ссылка';
  @override
  String get formatSmartHint =>
      'Рекомендуется. Российские сайты напрямую, остальное через VPN, DNS только через туннель.';
  @override
  String get formatFullHint => 'Весь трафик и DNS через VPN, включая российские сайты.';
  @override
  String get formatLinkHint => 'Ссылка vless://. Подходит почти любому клиенту; DNS настраивается в самом клиенте.';
  @override
  String get qrCode => 'QR';
  @override
  String get backupLink => 'Резерв';
  @override
  String get backupCopied => 'Резервная ссылка Hysteria2 скопирована';
  @override
  String get noBackup => 'Hysteria2 на этом сервере не установлена';
  @override
  String get reinstall => 'Переустановить или обновить';
  @override
  String get deleteServer => 'Убрать из приложения';
  @override
  String get deleteServerConfirm => 'Сервер и его ключ будут удалены с телефона. VPN на сервере продолжит работать.';
  @override
  String get checkSecurity => 'Проверить защиту';
  @override
  String get notInstalledYet => 'VPN на этом сервере ещё не установлен.';

  @override
  Map<String, String> get verifyTemplates => const {
    'svc_xray': 'Xray запущен',
    'svc_xray_down': 'Xray не запущен',
    'tunnel_xhttp': 'Туннель работает · {seconds} с',
    'tunnel_xhttp_failed': 'Основной туннель не прошёл проверку',
    'masquerade': 'Маскировка активна',
    'masquerade_failed': 'Сайт-маскировка не открылся',
    'tunnel_hy2': 'Резерв Hysteria2 готов',
    'tunnel_hy2_failed': 'Hysteria2 не прошла проверку',
    'svc_hy2_down': 'Hysteria2 не запущена',
    'adblock': 'Реклама блокируется',
    'adblock_failed': 'Блокировка рекламы не сработала',
    'firewall': 'Файрвол активен',
    'firewall_off': 'Файрвол выключен',
    'cert': 'Сертификат действителен',
    'cert_missing': 'Сертификат не найден',
    'site_ok': '{host} открывается',
    'site_nxdomain': '{host} не существует',
    'site_unreachable': '{host} не ответил',
    'site_dns_hijack': 'DNS хостера скрывает {host}',
  };

  @override
  String get security => 'Безопасность';
  @override
  String get checkedNow => 'проверено только что';
  @override
  String get checkAgain => 'Проверить снова';
  @override
  String checksDone(int count) => 'Проверено: $count';
  @override
  String get auditing => 'Проверяем сервер…';
  @override
  String get riskLow => 'Низкий риск';
  @override
  String get riskMedium => 'Средний риск';
  @override
  String get riskHigh => 'Высокий риск';
  @override
  String issuesSummary(int issues, int tips) =>
      '$issues ${_plural(issues, 'проблема', 'проблемы', 'проблем')} · $tips ${_plural(tips, 'совет', 'совета', 'советов')}';
  @override
  String passedSummary(int count) =>
      '$count ${_plural(count, 'проверка пройдена', 'проверки пройдены', 'проверок пройдено')}';
  @override
  String get needsFixing => 'Нужно исправить';
  @override
  String get allGood => 'В порядке';
  @override
  String fixIssues(int count) => 'Исправить $count ${_plural(count, 'проблему', 'проблемы', 'проблем')}';
  @override
  String get nothingToFix => 'Исправлять нечего';
  @override
  String get severityHigh => 'Высокий';
  @override
  String get severityMid => 'Средний';
  @override
  String get severityLow => 'Совет';

  @override
  Map<String, String> get areaNames => const {
    'ssh': 'Доступ по SSH',
    'network': 'Сеть',
    'updates': 'Обновления',
    'privacy': 'Приватность',
    'system': 'Система',
  };

  @override
  Map<String, String> get checkIssueTitles => const {
    'geodata': 'Спискам рекламы {days} дн.',
    'ssh_password': 'Вход по паролю разрешён',
    'foreign_keys': 'Другие SSH-ключи: {count}',
    'firewall': 'Файрвол выключен',
    'open_ports': 'Открытые порты: {ports}',
    'fail2ban': 'Нет защиты от перебора',
    'auto_updates': 'Автообновления выключены',
    'pending_updates': 'Доступно обновлений: {count}',
    'reboot_required': 'Нужна перезагрузка',
    'journald': 'Журналы хранятся бессрочно',
    'xray_logs': 'Xray записывает посещения',
    'hoster_agent': 'Работает агент хостера',
    'time_sync': 'Время не синхронизировано',
    'secret_files': 'Ключи VPN доступны всем',
    'vpn_updates': 'VPN устарел',
    'ssh_port': 'SSH на стандартном порту 22',
    'sudo_users': 'Пользователи с sudo: {users}',
  };

  @override
  Map<String, String> get checkIssueDetails => const {
    'geodata': 'Новые рекламные домены не блокируются, пока списки не обновлены. На серверах, настроенных этой версией, они обновляются ежедневно; для старых нужна переустановка.',
    'ssh_password': 'Пароли подбирают боты круглые сутки. Вход по ключу у вас уже есть — пароль можно запретить.',
    'foreign_keys': 'Кроме этого телефона, сервер принимает ключи: {keys}. Оставьте знакомые, например ключ компьютера; по незнакомым можно войти в обход вас.',
    'firewall': 'Любой сервис на сервере виден из интернета. UFW оставит открытыми только SSH и VPN.',
    'open_ports': 'Видны из интернета: {services}. Закроем их в файрволе, локально они продолжат работать.',
    'fail2ban': 'Никто не блокирует адреса, которые подбирают доступ к SSH.',
    'auto_updates': 'Исправления уязвимостей не ставятся сами.',
    'pending_updates': 'Из них обновлений безопасности: {security}. Установка займёт пару минут.',
    'reboot_required': 'Обновлённые части системы заработают после перезагрузки. VPN будет недоступен около минуты.',
    'journald': 'Система помнит, кто и когда входил и подключался. Ограничим хранение сутками.',
    'xray_logs': 'В журнал Xray попадают адреса сайтов, которые вы открываете через VPN.',
    'hoster_agent': 'qemu-guest-agent позволяет хостеру выполнять команды на сервере. Отключение может сломать сброс пароля в панели хостера.',
    'time_sync': 'REALITY чувствителен к расхождению часов: VPN может не подключиться.',
    'secret_files': 'Любой пользователь сервера или взломанная служба может прочитать ключи VPN из: {files}. Доступ останется только у root и служб VPN.',
    'vpn_updates':
        'Новые версии: {versions}. Нажмите «Переустановить» в меню сервера — ключи и конфиги клиентов сохранятся.',
    'ssh_port': 'Сама по себе это не защита, но смена порта убирает шум сканеров из журналов. Меняется вручную.',
    'sudo_users': 'Убедитесь, что знаете каждого. Kitsune не удаляет пользователей.',
  };

  @override
  Map<String, String> get checkOkTitles => const {
    'geodata': 'Списки рекламы свежие',
    'ssh_password': 'Вход только по ключу',
    'foreign_keys': 'Других ключей нет',
    'firewall': 'Файрвол активен',
    'open_ports': 'Лишних портов нет',
    'fail2ban': 'fail2ban работает',
    'auto_updates': 'Автообновления',
    'pending_updates': 'Система обновлена',
    'reboot_required': 'Перезагрузка не нужна',
    'journald': 'Журналы недолго',
    'xray_logs': 'Логи Xray выключены',
    'hoster_agent': 'Агента хостера нет',
    'time_sync': 'Время точное',
    'secret_files': 'Ключи VPN защищены',
    'vpn_updates': 'VPN последней версии',
  };

  @override
  String get fixing => 'Исправление';
  @override
  String issueOf(int index, int total) => 'Проблема $index из $total';
  @override
  String get whyItMatters => 'Чем опасно';
  @override
  String get whatWeDo => 'Что сделаем';
  @override
  String get safetyNote =>
      'Страховка: если после изменения вы потеряете доступ, сервер сам вернёт всё как было через 90 секунд.';
  @override
  String get applyFix => 'Применить исправление';
  @override
  String get applying => 'Применяем…';
  @override
  String get verifyingAccess => 'Проверяем, что доступ сохранился…';
  @override
  String get nextIssue => 'Следующая проблема';
  @override
  String get seeResult => 'Посмотреть итог';
  @override
  String accessLost(int seconds) =>
      'После изменения не удалось переподключиться. Сервер сам отменит его в течение $seconds секунд.';

  @override
  Map<String, String> get fixDescriptions => const {
    'geodata': 'Скачаем свежие списки рекламы и маршрутизации.',
    'ssh_password': 'Отключим вход в SSH по паролю. Ваш ключ продолжит работать.',
    'foreign_keys': 'Удалим все ключи, кроме ключа этого телефона. Резервная копия останется на сервере.',
    'firewall': 'Включим UFW и оставим открытыми только SSH и порты VPN.',
    'open_ports': 'Закроем лишние порты в файрволе.',
    'fail2ban': 'Установим fail2ban — он блокирует адреса, подбирающие пароль к SSH.',
    'auto_updates': 'Включим автоматическую установку обновлений безопасности.',
    'pending_updates': 'Установим доступные обновления.',
    'reboot_required': 'Перезагрузим сервер.',
    'journald': 'Системные журналы будут храниться только один день.',
    'xray_logs': 'Отключим журнал посещений Xray и удалим старый.',
    'hoster_agent': 'Остановим и отключим агент хостинга.',
    'time_sync': 'Включим синхронизацию времени.',
    'secret_files': 'Разрешим читать файлы с ключами только root и службам VPN.',
  };

  @override
  Map<String, String> get fixResults => const {
    'geodata_updated': 'Списки рекламы и маршрутизации обновлены.',
    'geodata_failed': 'Не удалось скачать списки. Повторите позже.',
    'ssh_password_off': 'Вход по паролю запрещён. Вход по ключу проверен.',
    'keys_removed': 'Удалено ключей: {count}. Копия файла сохранена.',
    'firewall_on': 'Файрвол включён: SSH и VPN открыты.',
    'ports_closed': 'Закрыто в файрволе: {ports}.',
    'fail2ban_on': 'fail2ban включён: 8 неудачных попыток за 10 минут — бан на 30 минут.',
    'auto_updates_on': 'Обновления безопасности будут ставиться автоматически.',
    'updated': 'Обновления установлены.',
    'rebooting': 'Сервер перезагружается. VPN вернётся примерно через минуту.',
    'journald_limited': 'Журналы хранятся не дольше суток.',
    'xray_logs_off': 'Журнал посещений Xray отключён.',
    'secret_files_protected': 'Доступ к ключам VPN теперь только у root и служб VPN.',
    'agent_off': 'Агент хостера отключён.',
    'ntp_on': 'Синхронизация времени включена.',
    'already_ok': 'Уже исправлено.',
    'bad_id': 'Неверный запрос.',
    'busy': 'Это исправление уже выполняется на сервере.',
    'confirmed': 'Изменение подтверждено.',
    'install_failed': 'Не удалось установить нужный пакет. Проверьте доступ сервера в интернет и повторите.',
    'no_authorized_keys': 'Файл SSH-ключей не найден.',
    'no_rollback': 'Для этого исправления нечего отменять.',
    'no_sshd_include': 'Настройки SSH на этом сервере нельзя изменить автоматически.',
    'no_xray_config': 'Конфиг Xray не найден.',
    'ntp_failed': 'Не удалось включить синхронизацию времени.',
    'rollback_failed': 'Не удалось отменить изменение.',
    'sshd_rejected': 'SSH не принял настройку, ничего не изменено.',
    'undone': 'Изменение отменено.',
    'unknown_command': 'Скрипт на сервере устарел. Обновите приложение и повторите.',
    'unknown_fix': 'Скрипт на сервере устарел. Обновите приложение и повторите.',
    'package_lock_busy': 'Другой установщик пакетов занят уже 20 минут. Попробуйте позже.',
    'upgrade_failed': 'Не удалось установить обновления. Повторите через несколько минут.',
    'would_lock_out': 'Не осталось бы ни одного ключа, поэтому ничего не удалено — доступ сохранён.',
    'xray_rejected': 'Xray не принял новый конфиг, ничего не изменено.',
    'service_failed': 'Служба не запустилась после изменения, поэтому оно отменено.',
  };

  @override
  String get serverProtected => 'Сервер защищён';
  @override
  String get serverImproved => 'Сервер стал безопаснее';
  @override
  String scoreChange(int before, int after) => 'Было $before → стало $after';
  @override
  String get changes => 'Что изменилось';
  @override
  String get noChanges => 'Изменений не было.';
  @override
  String get undo => 'Откатить';
  @override
  String get undone => 'Изменение отменено';
}
