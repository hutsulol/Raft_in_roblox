# Что загрузить в Roblox

Брать полноразмерные оригиналы из `ref/shop/editable`. В `docs/shop/art` лежат только миниатюры и кадры для сравнения. В [ShopConfig.lua](../../src/ReplicatedStorage/ShopConfig.lua) подставлять числовые ID изображений, не ссылки. Пустая строка отключает продажу.

| Поле | Исходный файл |
|---|---|
| images.badge | assets/limited-offer-badge.png |
| images.title | assets/swap7-title.png |
| images.product | assets/event-product-authentic.png |
| images.pirate | assets/event-pirate-hq.png |
| images.plaque | assets/event-buy-plaque.png |
| images.pack | assets/event-pack.png |
| images.seal | assets/event-scene-seal.png, сохранить 934×164 для нарезки |
| images.body | assets/event-scene-body-v2.png |
| sales · captain | uploads/ghy43eg.png, сначала согласовать и исправить состав |
| sales · kraken | uploads/pasted-1786553247157-0.png |
| currency · stack | assets/pirate-coins-500-glow.png |
| currency · bag | assets/pirate-coins-2000-glow.png |
| sales · chest | offer-chest.png — нужен новый арт, в макете эмодзи |
| sales · storm | offer-storm.png — нужен новый арт, в макете эмодзи |
| pass.image | free-ad-30.png — нужен новый арт, в макете заглушка |
| coin | Уже есть ID 93617165412571. Для совпадения с HTML можно заменить на assets/pirate-coin.png |

Для запасных иллюстраций карточек при отсутствии модели можно использовать `assets/item-wood.png`, `item-leaves.png`, `item-stone.png`, `item-plastic.png`, `item-iron-ore.png`, `item-rope.png`, `character-rose.png`, `character-coldcap.png`, `building-farm.png`, `building-fishing.png`, `building-tavern.png`. Поле `cards[ключ].image` задаётся после построения таблицы. Для Cannon есть ID. Остальные получают модель либо знак и текст на карточке.

Звуки — `assets/purchase-pop-reward-v4.mp3` → `sounds.purchase` (0,75) и `assets/sold-denial-v2.mp3` → `sounds.sold` (0,25). Без ID звук не воспроизводится.

Нужны шесть отдельных Developer Products — captain 400, kraken 390, chest 195, storm 340, stack 25, bag 100 Robux. Для Free Ad нужен Game Pass за 349 Robux. Не переиспользовать ID других систем. SWAP 7 оплачивается Pirate, подарок и часовая лавка не требуют Developer Products.
