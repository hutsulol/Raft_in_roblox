# Ручное оружие R15 и R6

[Анимации R15 и остроги](../../docs/arms/r15.md) · [Клипы R15](../../out/r15) · [Немой ролик](../../out/arms_r15.mp4) · [Перезарядки](../../out/reload_r15.mp4)

[Инструкция для Studio](../../out/HANDOFF.md) описывает подготовку мешей, таблицу ID звуков и стенд. `ArmDefs.ARMS_ENABLED = false`. Сервер ведёт боезапас в экземпляре Tool. У Rem восемь лучей с общей суммой урона за один выстрел. Остальные используют один луч. Полёт и взрыв РПГ декоративные.

## Воспроизведение материалов R6

Запуск из корня проекта в PowerShell. Нужны Blender 4.5 со встроенным NumPy и локальный bin/lune.exe. Для рендера используются 11 пар GLB и JSON в `ref_arms/exports`. Переменная ARSENAL позволяет указать другое расположение тех же экспортов. Сборка не меняет исходники.

```powershell
$blender = "C:/Program Files/Blender Foundation/Blender 4.5/blender.exe"
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/render.py -- sheet
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/render.py -- compare
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/render.py -- visibility
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/render.py -- movie
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/render.py -- puffs
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/impacts.py
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/finish.py
& $blender -b --factory-startup --python-exit-code 1 --python tools/arms/audit.py
```

- `render.py` переводит оси, pivots, габариты и метки GLB в `out/arms-input.json`. Для этого набора PM, Orel, Piton и Uzi имеют масштаб 0,74, остальные 0,68. В исходных JSON у большинства подвижных деталей первой координатой задано направление ствола. У Cylinder и Rocket сохранены обычные оси Blender. В Studio эти пересчёты уже включены в Prepare.luau.
- `Bake.luau` и `Pose.luau` вызывают игровые ArmMotion и WeaponMotion для каждой позы. Получается временный `out/arms-poses.json`. Презентационные очереди начинаются с неполного магазина для показа последнего патрона. В Studio стенд опустошает полный магазин.
- Режим sheet делает 66 кадров. Compare ставит рядом реальные ключи Watch из `ref_arms/baypistol/review/EnemyMotion/EnemyMotion_Studio.rbxlx`, винтовку из `ref_arms/watch` и позы АК. Movie создаёт лист и кадры `out/frames` при 24 кадрах/с. Персонаж Watch загружается из проекта вместе с текстурами и привязками из сцены EnemyMotion. Ортографический профиль сменяется перспективной камерой за правым плечом. Это приближение к игровому ракурсу. Положение штатной камеры нужно сверить в Studio.
- Режим visibility сравнивает проекции до и после изменения хвата. `side-before.json` хранит матрицы последнего кадра до первого выстрела каждой модели из предыдущей запечённой версии. Результаты и методика — в [таблице](../../out/visibility.md).
- В режиме puffs создаются полупрозрачные слои `out/puffs` по тем же позициям дула и матрицам камеры. render.py и finish.py не открывают аудиофайлы.
- `impacts.py` рендерит в `out/hits` крупные планы попаданий. Длинный монтаж помещает их под линию ствола. Параметры скорости, ускорения и числа частиц взяты из ArmFX. Масштаб для каждой мишени рассчитан под размер врезки. Для просмотра четырёх пробных кадров запустите finish.py с аргументами `-- full preview`.
- `audit.py` проверяет оба MP4, кадры и события JSON, вспышки, положение механизмов, контакт с магазином, глубину касания коробки и зазоры у головы и корпуса. Итоги сохраняются в `out/qa.json`, `out/video-check.jpg` и `out/short-check.jpg`.

## Передача для озвучивания

Обе версии немые. После монтажа передайте Claude каждый MP4 с его одноимённым `-sync.json`. Элемент `events` имеет вид `[кадр, ID оружия, ключ, 0]`. Последнее поле оставлено для совместимости. Нумерация кадров начинается с нуля, время в секундах равно номеру кадра, делённому на fps. События одинакового кадра нужно оставить одновременно. Ранее сделанный звуковой банк отклонён владельцем и в монтаж не входит.
