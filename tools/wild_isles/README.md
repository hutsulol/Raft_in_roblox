# Восемь островов по плану от 28 декабря

Работайте из корня копии. Режим `--plans` читает `plans.py` и берёт исходные данные трёх дворов из `pirates.json`. Старые режимы сборки предназначены для других наборов и перезапишут соответствующие шаблоны. Запускайте только один режим.

Нужны локальный набор LowBay по пути `OCEAN_ROOT` (по умолчанию `E:/Projects/RobloxOcean`), Python 3.11 из Blender с numpy и zstandard, SciPy и Pillow из `tools/python_vendor` набора. Общие функции триангуляции и UV находятся в соседней папке `poison_cove`. Для рендеров нужен Blender 4.5, для листов — Arial.

```powershell
$env:PYTHONDONTWRITEBYTECODE = '1'
$env:PYTHONUTF8 = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$blender = 'C:/Program Files/Blender Foundation/Blender 4.5/blender.exe'
$python = 'C:/Program Files/Blender Foundation/Blender 4.5/4.5/python/bin/python.exe'
& $python tools/wild_isles/build.py out --plans
./bin/lune.exe run tools/wild_isles/pack.luau out --plans
foreach ($key in (Get-Content -Raw out/plans.json | ConvertFrom-Json)) {
    & $python tools/wild_isles/validate.py "out/$key"
    & $blender -b --factory-startup --python-exit-code 1 -P tools/lightkeep/review.py -- "$PWD/out/$key" above sea beach
}
& $python tools/wild_isles/sheet.py out
./bin/lune.exe run tests/island_rotation.luau
```

Для отдельного острова укажите ключ после `--plans` у build и pack. Режим `--draft` пропускает запекание атласа, его результат годится только для просмотра геометрии. Сборка пишет в `out` и обновляет соответствующие атласы и модели в `src/ReplicatedStorage`. Проверка читает заново записанный RBXMX в pack, затем сверяет сетку, посадки и коллизии в validate. Итоговый файл для Studio заканчивается на `Isle_SCENE.rbxmx`. Описание импорта и подключения ротации — в [отчёте](../../out/REPORT.md).
