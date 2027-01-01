// Stands between SkyrimWebMonitor's page and the SkyrimDS plugin. The plugin sends whole lines ("S {...}" for
// the character, "I [...]" for the inventory); the page asks for named fields. Unknown fields stay out.
(function () {
  'use strict';
  const WEAPONS = ['HandToHandMelee', 'OneHandSword', 'OneHandDagger', 'OneHandAxe', 'OneHandMace',
    'TwoHandSword', 'TwoHandAxe', 'Bow', 'Staff', 'Crossbow'];
  const TWO_HANDED = [5, 6, 7, 9];
  const ARMORS = ['Light', 'Heavy', 'Clothing'];
  const HANDS = [null, 'right', 'left', 'both'];
  const LISTS = { Weapons: 'Weapon', Apparel: 'Apparel', Books: 'Book', Potions: 'Potion', Food: 'Food',
    Ingredients: 'Ingredient', Misc: 'Misc', Ammo: 'Ammo', Keys: 'Key', Scrolls: 'Scroll' };
  // The weapons page also shows ammunition.
  const SHARED = { Weapons: 'Ammo' };

  let status = 'waiting';
  let stats = null;
  let items = [];
  const messageListeners = [];
  const statusListeners = [];
  const subscriptions = new Map();

  const fields = {
    'App::Features': () => ['player', 'inventory'],
    'Game::Status': () => {
      const s = stats || {};
      const ready = !!s.game && !s.load && !s.talk && !s.pause;
      return { paused: !!s.pause, loading: !!s.load, inMainMenu: !!s.menu, inDialogue: !!s.talk, inCombat: !!s.fight,
        dead: !!s.game && s.health[0] <= 0, controlsEnabled: ready, canAct: ready && s.health[0] > 0 };
    },
    'Player::Name': () => stat('name'),
    'Player::Location': () => stat('place'),
    'Player::Level': () => stat('level'),
    'Player::CarryWeight': () => stat('carry'),
    'Player::InventoryWeight': () => stat('carried'),
    'Inventory::Gold': () => stat('gold'),
    'Inventory::Categories': () => Object.keys(LISTS)
      .map((id) => ({ categoryId: id, name: id, count: list(LISTS[id]).length + (SHARED[id] ? list(SHARED[id]).length : 0) }))
      .filter((category) => category.count > 0),
  };
  for (const [name, key] of [['Health', 'health'], ['Magicka', 'magicka'], ['Stamina', 'stamina']]) {
    fields['ActorValue::k' + name] = () => (stats && stats[key] ? stats[key][0] : null);
    fields['ActorValue::k' + name + '::Base'] = () => (stats && stats[key] ? stats[key][1] : null);
  }
  for (const id of Object.keys(LISTS)) fields['Inventory::Items::' + id] = () => list(LISTS[id]);

  function stat(key) { return stats && stats[key] !== undefined ? stats[key] : null; }

  function list(category) { return items.filter((item) => item.categoryType === category); }

  function expand(raw) {
    const item = { formId: raw.f, name: raw.n, categoryType: raw.t, count: raw.c, weight: raw.w, value: raw.v,
      isFavorite: !!raw.h, isStolen: false, isEquipped: raw.e > 0 };
    if (raw.t === 'Weapon') {
      Object.assign(item, { weaponType: WEAPONS[raw.k % 10] || null, isTwoHanded: TWO_HANDED.includes(raw.k % 10),
        equippedHand: HANDS[raw.e], damage: raw.d, enchantment: null, equipSlots: [] });
    } else if (raw.t === 'Apparel') {
      Object.assign(item, { armorType: ARMORS[raw.k] || null, armorRating: raw.d, bodySlots: [], enchantment: null });
    } else if (raw.t === 'Ammo') {
      item.damage = raw.d;
    } else if (raw.t === 'SoulGem') {
      // The page would show a size and a soul, which the plugin does not read.
      item.categoryType = 'Misc';
    } else {
      item.effects = [];
    }
    return item;
  }

  function read(wanted) {
    const out = {};
    for (const [alias, key] of Object.entries(wanted || {})) if (fields[key]) out[alias] = fields[key]();
    return out;
  }

  function tell(message) {
    const text = JSON.stringify(message);
    for (const listener of messageListeners) listener(text);
  }

  function push() {
    for (const [id, subscription] of subscriptions) {
      const values = read(subscription.fields);
      const text = JSON.stringify(values);
      if (text === subscription.sent) continue;
      subscription.sent = text;
      tell({ type: 'data', id, ts: Date.now(), fields: values });
    }
  }

  function setStatus(next) {
    if (next === status) return;
    status = next;
    if (next !== 'connected') {
      subscriptions.clear();
      stats = null;
      items = [];
    }
    for (const listener of statusListeners) listener(next);
  }

  function run(message) {
    const kind = { equip: 'EQUIP', unequip: 'UNEQUIP' }[message.command];
    const known = kind && /^0x[0-9A-Fa-f]{8}$/.test(message.formId || '');
    const hand = Math.max(0, HANDS.indexOf(message.hand || null)) % 3;
    const success = !!known && window.SkyrimDS.send(kind + ' ' + message.formId + ' ' + hand);
    tell({ type: 'commandResult', id: message.id, success, ...(success ? {} : { error: 'Not available' }) });
  }

  window.droiddeck = {
    info: { id: 'skyrimds', gameFiles: false, commands: true },
    onMessage(listener) { messageListeners.push(listener); },
    onStatus(listener) { statusListeners.push(listener); setTimeout(() => listener(status), 0); },
    send(text) {
      if (status !== 'connected') return false;
      const message = JSON.parse(text);
      if (message.type === 'subscribe') {
        subscriptions.set(message.id, { fields: message.fields, sent: null });
        setTimeout(push, 0);
      } else if (message.type === 'unsubscribe') {
        if (message.id) subscriptions.delete(message.id);
        else subscriptions.clear();
      } else if (message.type === 'unsubscribe_all') {
        subscriptions.clear();
      } else if (message.type === 'query') {
        setTimeout(() => tell({ type: 'data', id: message.id, ts: Date.now(), fields: read(message.fields) }), 0);
      } else if (message.type === 'command') {
        setTimeout(() => run(message), 0);
      }
      return true;
    },
  };

  // Called by the app.
  window.skyrimds = {
    status: setStatus,
    line(text) {
      if (text.startsWith('S ')) stats = JSON.parse(text.slice(2));
      else if (text.startsWith('I ')) items = JSON.parse(text.slice(2)).map(expand).sort((a, b) => a.name.localeCompare(b.name));
      else return;
      push();
    },
  };
})();
