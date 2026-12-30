<p align="center">
  <img src="assets/branding/launcher.png" alt="Falling Pickaxe" width="116">
</p>

<h1 align="center">Falling Pickaxe</h1>
<p align="center"><b>Разбей породу. Пройди глубже. Создай следующую кирку.</b></p>
<p align="center">
  Android 7.0+ · Офлайн · Без рекламы · Версия 0.5.28
</p>
<p align="center">
  <a href="https://github.com/xurdeeh/falling-pickaxe/releases/download/v0.5.28/Falling-Pickaxe-0.5.28-release.apk"><b>Скачать APK</b></a>
  · <a href="https://github.com/xurdeeh/falling-pickaxe/releases/latest">Последний релиз</a>
</p>

Falling Pickaxe — мобильная аркада о добыче ресурсов с управлением в одно касание. Отправьте кирку в глубины шахты: она падает, вращается, отскакивает от породы и разбивает блоки, пока не закончится прочность. Каждый спуск отличается от предыдущего.

Добытые материалы остаются после забега. Используйте их на верстаке, чтобы создать более мощные кирки, увеличить их прочность и эффективность, открыть другие миры и установить новые рекорды.

## Скриншоты

<table>
  <tr>
    <th>Главное меню</th>
    <th>Верхний мир</th>
    <th>Огненный мир</th>
  </tr>
  <tr>
    <td><a href="docs/screenshots/menu.png"><img src="docs/screenshots/menu.png" alt="Главное меню" width="220"></a></td>
    <td><a href="docs/screenshots/mine.png"><img src="docs/screenshots/mine.png" alt="Верхний мир" width="220"></a></td>
    <td><a href="docs/screenshots/fire.png"><img src="docs/screenshots/fire.png" alt="Огненный мир" width="220"></a></td>
  </tr>
  <tr>
    <th>Верстак</th>
    <th>Шахтёрская база</th>
    <th>Коллекция</th>
  </tr>
  <tr>
    <td><a href="docs/screenshots/workshop.png"><img src="docs/screenshots/workshop.png" alt="Верстак" width="220"></a></td>
    <td><a href="docs/screenshots/base.png"><img src="docs/screenshots/base.png" alt="Шахтёрская база" width="220"></a></td>
    <td><a href="docs/screenshots/collection.png"><img src="docs/screenshots/collection.png" alt="Коллекция" width="220"></a></td>
  </tr>
</table>

*Кадры из игры версии 0.5.28; нажмите на изображение, чтобы открыть его в полном размере.*


## Что есть в игре

- **10 кирок** с разными характеристиками и двумя ветками улучшений: прочность и эффективность.
- **5 миров:** Верхний мир, Огненный мир, Пустота, Затерянный храм и Бездонная шахта. Разные породы, редкие материалы и особые условия спуска.
- **50 добываемых материалов**, используемых в крафте, улучшениях и восстановлении базы.
- **Бонусы в шахте:** TNT разрушает соседние блоки, наковальня восстанавливает прочность, верстак временно усиливает кирку.
- **Шахтёрская база:** восстановите кузницу, склад, подъёмник и ремонтную станцию. У каждого здания 10 рангов с постепенным визуальным развитием и бонусами.
- **Коллекция:** артефакты, 45 достижений, 12 испытаний с наградами и личные рекорды.
- **Комфортная игра:** локальные сохранения, продолжение прерванного забега, настройка звука и вибрации, автоматическая частота кадров в зависимости от экрана и возможностей устройства.

## Установка на Android

| Требование | |
| --- | --- |
| ОС | Android 7.0 (API 24) или новее |
| Архитектура | 64-битная ARM64 (arm64-v8a) или x86_64 |
| Интернет | Не требуется для игры |

1. [Скачайте APK](https://github.com/xurdeeh/falling-pickaxe/releases/download/v0.5.28/Falling-Pickaxe-0.5.28-release.apk) (~80 МБ).
2. Откройте скачанный файл на телефоне. Если Android запросит разрешение на установку приложений из этого источника, подтвердите его только для доверенного источника.
3. Запустите Falling Pickaxe.

32-битные устройства не поддерживаются. [Контрольная сумма SHA-256](https://github.com/xurdeeh/falling-pickaxe/releases/download/v0.5.28/SHA256SUMS.txt) доступна рядом с APK.

## Для разработчиков

Откройте `project.godot` в [Godot 4.8 Standard](https://godotengine.org/) и нажмите F5. Для запуска из командной строки: `godot --path .`.

<details>
<summary>Сборка APK и проверки</summary>

Понадобятся шаблоны экспорта той же версии Godot, JDK 17 и Android SDK (платформа 36, Build Tools 36.1.0). Укажите локальные пути в настройках редактора Godot. У проекта один пресет экспорта, `Android`. Для своего release APK настройте ключ подписи локально; ключей, паролей и настроек разработчика в репозитории нет.

Создайте папку `artifacts` и выполните:

```sh
godot --headless --path . --import
godot --headless --path . --export-release "Android" artifacts/Falling-Pickaxe-0.5.28.apk
```

Android не установит APK поверх экземпляра приложения, подписанного другим ключом.

В чистой копии сначала выполните импорт ресурсов. Для тестов используйте отдельный профиль или эмулятор, а не свои игровые сохранения.

```sh
python tests/verify_stage5_art_hashes.py
godot --headless --path . --script res://tests/test_trial_notice.gd
```

</details>

## Лицензии компонентов

См. [источники и лицензии](docs/third-party-notices.md) и [полные тексты лицензий](assets/licenses/). Для производных от REFI Textures действует CC BY-SA 4.0, а отдельные звуковые эффекты имеют собственные лицензии. Указанные условия относятся к перечисленным компонентам; они не устанавливают общую лицензию на игровой код.
