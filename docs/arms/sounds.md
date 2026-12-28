# Банк ручного оружия первой версии

Архив отклонённого варианта. Новые звуки готовит Claude по меткам out/arms-sync.json и out/reload-sync.json. Актуальные ролики передаются без звуковой дорожки.

Сборка tools/arms/sound.py, 48 кГц, моно Vorbis. Записи проекта и готовые эффекты взяты локально. Новых генераторов и библиотек нет.

* Shot1–6, Cloth, Step, Clink и Surf соответствуют одноимённым OGG в DuskTide_Watch_v5/runtime/DuskTide_Watch_v5. Shot — готовые миксы Encore на основе ударов и ранее добавленных шумовых слоёв. Исходная природа каждого слоя библиотеки не подтверждена.
* Impact1 и Impact2 — WAV в R6_DuskTide_Encore_v3/build/foley. По build/mix.py это фрагменты Boat_Explosion_v1 и v2. В BayPistol и sounds/tidemill этой копии подходящих отдельных записей нет.
* Четыре варианта используют разные исходные атаки, корпус, механику и отражения. Дальний вариант приглушён отдельно. У РПГ fire — пуск. Механика — монтаж имеющихся щелчков, шагов и ткани. Полёт — прибой и затухающий удар.
* out/sounds.ogg идёт в порядке строк. Замеры сделаны после декодирования. Уровень — максимум K-взвешенного окна 400 мс, пик — выборочный dBFS, атака — первое превышение 5% пика. Разные роли имеют разные целевые уровни.

|Файл в out/audio|Источники|Уровень|Пик|Атака, мс|
|---|---|---:|---:|---:|
|PM_fire1.ogg|Shot1, Impact1, Clink, Step|-18.55|-3.13|0.146|
|PM_fire2.ogg|Shot2, Impact2, Clink, Step|-18.57|-3.59|0.146|
|PM_fire3.ogg|Shot3, Impact1, Clink, Step|-18.53|-3.44|0.062|
|PM_fire4.ogg|Shot4, Impact2, Clink, Step|-18.59|-4.11|0.104|
|PM_far.ogg|Shot5, Impact1, Clink, Step|-24.04|-8.13|0.083|
|PM_click.ogg|Clink, Step|-29.96|-11.57|0.104|
|PM_out.ogg|Clink, Cloth, Step|-26.79|-12.61|0.146|
|PM_in.ogg|Step, Clink, Cloth|-26.46|-9.82|0.042|
|PM_bolt.ogg|Cloth, Clink, Step|-26.54|-10.78|0.312|
|PM_case.ogg|Clink, Step|-31.95|-16.52|0.125|
|Orel_fire1.ogg|Shot3, Impact2, Clink, Step|-18.53|-5.72|0.167|
|Orel_fire2.ogg|Shot4, Impact1, Clink, Step|-18.54|-5.24|0.146|
|Orel_fire3.ogg|Shot5, Impact2, Clink, Step|-18.53|-4.0|0.104|
|Orel_fire4.ogg|Shot6, Impact1, Clink, Step|-18.54|-5.41|0.208|
|Orel_far.ogg|Shot1, Impact2, Clink, Step|-24.03|-11.37|0.25|
|Orel_click.ogg|Clink, Step|-29.96|-12.97|0.125|
|Orel_out.ogg|Clink, Cloth, Step|-26.78|-13.07|0.208|
|Orel_in.ogg|Step, Clink, Cloth|-26.52|-10.53|0.104|
|Orel_bolt.ogg|Cloth, Clink, Step|-26.55|-12.16|0.458|
|Orel_case.ogg|Clink, Step|-32.03|-17.59|0.167|
|Piton_fire1.ogg|Shot5, Impact1, Clink, Step|-18.56|-4.1|0.104|
|Piton_fire2.ogg|Shot6, Impact2, Clink, Step|-18.52|-3.96|0.167|
|Piton_fire3.ogg|Shot1, Impact1, Clink, Step|-18.55|-4.33|0.167|
|Piton_fire4.ogg|Shot2, Impact2, Clink, Step|-18.58|-3.42|0.188|
|Piton_far.ogg|Shot3, Impact1, Clink, Step|-24.02|-10.83|0.458|
|Piton_click.ogg|Clink, Step|-29.95|-12.13|0.125|
|Piton_in.ogg|Step, Clink, Cloth|-26.5|-10.06|0.083|
|Piton_case.ogg|Clink, Step|-31.98|-17.09|0.146|
|Piton_open.ogg|Step, Clink, Cloth|-26.56|-11.98|0.104|
|Piton_close.ogg|Step, Clink|-26.45|-10.1|0.104|
|Uzi_fire1.ogg|Shot1, Impact2, Clink, Step|-18.6|-3.87|0.125|
|Uzi_fire2.ogg|Shot2, Impact1, Clink, Step|-18.5|-3.72|0.146|
|Uzi_fire3.ogg|Shot3, Impact2, Clink, Step|-18.56|-4.25|0.104|
|Uzi_fire4.ogg|Shot4, Impact1, Clink, Step|-18.58|-3.86|0.042|
|Uzi_far.ogg|Shot5, Impact2, Clink, Step|-24.01|-8.65|0.062|
|Uzi_click.ogg|Clink, Step|-30.0|-11.01|0.104|
|Uzi_out.ogg|Clink, Cloth, Step|-26.83|-11.93|0.146|
|Uzi_in.ogg|Step, Clink, Cloth|-26.51|-9.6|0.083|
|Uzi_bolt.ogg|Cloth, Clink, Step|-26.56|-10.61|0.312|
|Uzi_case.ogg|Clink, Step|-31.95|-16.25|0.125|
|PPSh_fire1.ogg|Shot3, Impact1, Clink, Step|-18.58|-2.84|0.104|
|PPSh_fire2.ogg|Shot4, Impact2, Clink, Step|-18.59|-3.56|0.083|
|PPSh_fire3.ogg|Shot5, Impact1, Clink, Step|-18.6|-3.59|0.062|
|PPSh_fire4.ogg|Shot6, Impact2, Clink, Step|-18.62|-2.73|0.146|
|PPSh_far.ogg|Shot1, Impact1, Clink, Step|-24.02|-7.32|0.25|
|PPSh_click.ogg|Clink, Step|-29.97|-10.89|0.083|
|PPSh_out.ogg|Clink, Cloth, Step|-26.8|-12.35|0.125|
|PPSh_in.ogg|Step, Clink, Cloth|-26.49|-9.65|0.062|
|PPSh_bolt.ogg|Cloth, Clink, Step|-26.58|-10.53|0.417|
|PPSh_case.ogg|Clink, Step|-31.95|-16.36|0.104|
|AK_fire1.ogg|Shot5, Impact2, Clink, Step|-18.59|-3.24|0.083|
|AK_fire2.ogg|Shot6, Impact1, Clink, Step|-18.51|-4.57|0.167|
|AK_fire3.ogg|Shot1, Impact2, Clink, Step|-18.52|-3.75|0.167|
|AK_fire4.ogg|Shot2, Impact1, Clink, Step|-18.54|-4.04|0.167|
|AK_far.ogg|Shot3, Impact2, Clink, Step|-24.0|-9.94|0.292|
|AK_click.ogg|Clink, Step|-29.94|-12.14|0.125|
|AK_out.ogg|Clink, Cloth, Step|-26.81|-12.58|0.167|
|AK_in.ogg|Step, Clink, Cloth|-26.48|-10.35|0.083|
|AK_bolt.ogg|Cloth, Clink, Step|-26.55|-11.61|0.271|
|AK_case.ogg|Clink, Step|-31.95|-16.98|0.146|
|M4_fire1.ogg|Shot1, Impact1, Clink, Step|-18.53|-3.53|0.146|
|M4_fire2.ogg|Shot2, Impact2, Clink, Step|-18.53|-3.8|0.167|
|M4_fire3.ogg|Shot3, Impact1, Clink, Step|-18.56|-3.51|0.125|
|M4_fire4.ogg|Shot4, Impact2, Clink, Step|-18.55|-4.5|0.104|
|M4_far.ogg|Shot5, Impact1, Clink, Step|-24.04|-8.44|0.104|
|M4_click.ogg|Clink, Step|-29.96|-11.76|0.104|
|M4_out.ogg|Clink, Cloth, Step|-26.79|-13.04|0.146|
|M4_in.ogg|Step, Clink, Cloth|-26.51|-9.86|0.083|
|M4_bolt.ogg|Cloth, Clink, Step|-26.51|-10.87|0.312|
|M4_case.ogg|Clink, Step|-31.95|-16.59|0.125|
|Rem_fire1.ogg|Shot3, Impact2, Clink, Step|-18.51|-5.82|0.167|
|Rem_fire2.ogg|Shot4, Impact1, Clink, Step|-18.56|-5.59|0.167|
|Rem_fire3.ogg|Shot5, Impact2, Clink, Step|-18.49|-5.63|0.125|
|Rem_fire4.ogg|Shot6, Impact1, Clink, Step|-18.51|-6.16|0.271|
|Rem_far.ogg|Shot1, Impact2, Clink, Step|-24.04|-12.44|0.229|
|Rem_click.ogg|Clink, Step|-29.97|-13.1|0.146|
|Rem_in.ogg|Step, Clink, Cloth|-26.48|-10.68|0.104|
|Rem_case.ogg|Clink, Step|-31.98|-17.67|0.188|
|Rem_pump.ogg|Cloth, Clink, Step|-26.58|-14.48|0.479|
|SVD_fire1.ogg|Shot5, Impact1, Clink, Step|-18.53|-4.69|0.104|
|SVD_fire2.ogg|Shot6, Impact2, Clink, Step|-18.53|-4.26|0.188|
|SVD_fire3.ogg|Shot1, Impact1, Clink, Step|-18.51|-4.81|0.083|
|SVD_fire4.ogg|Shot2, Impact2, Clink, Step|-18.53|-3.78|0.188|
|SVD_far.ogg|Shot3, Impact1, Clink, Step|-24.0|-10.73|0.208|
|SVD_click.ogg|Clink, Step|-29.97|-12.94|0.125|
|SVD_out.ogg|Clink, Cloth, Step|-26.77|-12.91|0.188|
|SVD_in.ogg|Step, Clink, Cloth|-26.51|-10.58|0.083|
|SVD_bolt.ogg|Cloth, Clink, Step|-26.57|-11.98|0.229|
|SVD_case.ogg|Clink, Step|-31.96|-17.46|0.167|
|PKM_fire1.ogg|Shot1, Impact2, Clink, Step|-18.49|-6.28|0.25|
|PKM_fire2.ogg|Shot2, Impact1, Clink, Step|-18.51|-6.0|0.25|
|PKM_fire3.ogg|Shot3, Impact2, Clink, Step|-18.51|-5.76|0.188|
|PKM_fire4.ogg|Shot4, Impact1, Clink, Step|-18.54|-5.72|0.167|
|PKM_far.ogg|Shot5, Impact2, Clink, Step|-24.03|-11.52|0.125|
|PKM_click.ogg|Clink, Step|-29.95|-13.01|0.146|
|PKM_out.ogg|Clink, Cloth, Step|-26.77|-13.46|0.188|
|PKM_in.ogg|Step, Clink, Cloth|-26.5|-10.72|0.104|
|PKM_bolt.ogg|Cloth, Clink, Step|-26.55|-12.31|0.458|
|PKM_case.ogg|Clink, Step|-31.95|-17.47|0.188|
|PKM_open.ogg|Step, Clink, Cloth|-26.56|-12.88|0.146|
|PKM_close.ogg|Step, Clink|-26.48|-10.41|0.167|
|PKM_feed.ogg|Clink|-26.51|-15.69|0.188|
|RPG_fire1.ogg|Shot3, Impact1, Clink, Step, Surf|-18.51|-6.65|0.208|
|RPG_fire2.ogg|Shot4, Impact2, Clink, Step, Surf|-18.53|-6.36|0.188|
|RPG_fire3.ogg|Shot5, Impact1, Clink, Step, Surf|-18.55|-5.13|0.146|
|RPG_fire4.ogg|Shot6, Impact2, Clink, Step, Surf|-18.51|-6.92|0.271|
|RPG_far.ogg|Shot1, Impact1, Clink, Step, Surf|-24.02|-11.08|0.25|
|RPG_click.ogg|Clink, Step|-29.95|-13.65|0.146|
|RPG_in.ogg|Step, Clink, Cloth|-26.48|-10.75|0.125|
|RPG_flight.ogg|Surf, Impact2|-24.1|-12.97|0.042|
|RPG_boom.ogg|Impact1, Impact2, Shot6|-18.51|-6.68|0.104|
