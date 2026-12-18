import { conditionIcon, typeIcon } from "./emblems.js";
import { effectLabel, typeHelp } from "./type-guide.js";
import { art, escape, item, itemArt, pad, species, titleCase, trainerInfo } from './ui.js';

const conditions = {
  Burn: 'Lose ¹⁄₁₆ max HP per turn.',
  Freeze: '20% chance to thaw before a move.',
  Paralysis: 'Speed −25%. 25% chance to miss a turn.',
  Poison: 'Lose ⅛ max HP per turn.',
  Sleep: 'Cannot attack for 1–3 turns.',
  Drowsy: 'Take 1.33× damage and move slower.',
};

const outcomes = {
  'player-won': 'You won the battle!',
  'opponent-won': 'You lost the battle.',
  'all-fainted': 'Draw. Both teams fainted.',
  'round-limit': 'Draw. Turn limit reached.',
};

function statusName(status) {
  return status.startsWith('sleep') ? 'Sleep ' + status.slice(-1) : titleCase(status);
}

function conditionText(status) {
  if (status.startsWith('sleep')) {
    const turns = status.slice(-1);
    return `asleep for ${turns} more turn${turns === '1' ? '' : 's'}`;
  }
  return {
    healthy: 'healthy', burn: 'burned', freeze: 'frozen',
    paralysis: 'paralyzed', poison: 'poisoned', drowsy: 'drowsy',
  }[status];
}

function badge(label, kind, icon = '') {
  return `<span class="badge ${escape(kind)}">${icon}${escape(label)}</span>`;
}

function fighter(team, side, label) {
  const current = team.members[team.active - 1];
  const living = team.members.filter(p => p.hp > 0).length;
  const percent = current.hp / current.maxHp * 100;
  const color = percent <= 20 ? 'critical' : percent <= 55 ? 'warning' : '';
  const status = current.hp === 0 ? 'fainted' : current.status;
  return `<div class="${side}">
    <p class="team-count"><b>${escape(label)}</b>${living} / ${team.members.length} remaining</p>
    <div class="platform"><img alt="" src="/art/battle-platform${side === 'ally' ? '' : '1'}.svg"></div>
    <div class="fighter${current.hp ? '' : ' fainted'}">${art(current.id)}</div>
    <div class="hp-panel">
      <div><strong>${escape(current.name)}</strong><small>${current.types.map(titleCase).join(' / ')} · Lv. 50</small></div>
      <div class="hp-track"><span class="${color}" style="width: ${percent}%"></span></div>
      <div>${current.hp} / ${current.maxHp} HP
        ${status === 'healthy' ? '' : badge(statusName(status), status.replace(/\d$/, ''), conditionIcon(status))}
      </div>
    </div>
  </div>`;
}

function guide(available) {
  return `<section class="guide">
    <h2>Know your status</h2>
    <p>Burn and poison deal damage at the end of each turn.</p>
    <dl>${Object.entries(conditions).map(([name, detail]) => `
      <dt class="badge ${name.toLowerCase()}">${conditionIcon(name.toLowerCase())}${name}</dt><dd>${detail}</dd>`).join('')}
    </dl>
    <footer>
      ${available ? '<button class="hint" data-tab="bag">Need a cure? Open your bag.</button>' : ''}
      <small>Burn Heal · Ice Heal · Paralyze Heal · Antidote · Awakening</small>
    </footer>
  </section>`;
}

// The engine emits absolute HP values. Replay the log from each species’ max
// HP so that a resumed battle reports the same damage and recovery per turn.
function historyRows(history, teams, opponent) {
  const hp = new Map();
  const conditions = new Map();
  const active = { player: 1, opponent: 1 };
  let hit;
  const rounds = [];
  const trainer = side => side === 'player' ? 'You' : opponent;
  const member = ([side, slot]) => teams[side].members[slot - 1];
  const name = ref => (ref[0] === 'opponent' ? 'Foe ' : '') + member(ref).name;

  for (const [round, [event, ref, value, extra, target]] of history) {
    if (rounds.at(-1)?.round !== round) rounds.push({ round, rows: [] });
    const rows = rounds.at(-1).rows;
    const add = (text, detail = '') => rows.push({ text, detail });
    const effect = text => {
      const previous = rows.at(-1);
      if (previous && !previous.detail) previous.detail = text;
      else add(text);
    };

    switch (event) {
      case 'move':
      case 'miss': {
        const move = member(ref).moves.find(m => m.id === value);
        const side = ref[0] === 'player' ? 'opponent' : 'player';
        const defender = member([side, active[side]]);
        const multiplier = move?.power ? defender.multipliers[move.element] : 1;
        const miss = event === 'miss';
        add(`${name(ref)} used ${move?.name ?? 'Struggle'}.`, miss ? 'It missed.' : multiplier === 0 ? 'It had no effect.' : '');
        hit = !miss && multiplier && (move?.power || value === null) ? { defender, multiplier } : null;
        break;
      }
      case 'hp': {
        const pokemon = member(ref);
        const diff = value - (hp.get(pokemon) ?? pokemon.maxHp);
        hp.set(pokemon, value);
        if (diff >= 0) {
          effect(`${name(ref)} recovered ${diff} HP.`);
        } else if (hit?.defender === pokemon) {
          const prefix = hit.multiplier > 1 ? 'Super effective! ' : hit.multiplier < 1 ? 'Not very effective. ' : '';
          effect(`${prefix}${name(ref)} lost ${-diff} HP.`);
          hit = null;
        } else {
          const status = conditions.get(pokemon);
          if (status === 'burn' || status === 'poison') {
            add(`${name(ref)} is hurt by ${status}.`, `${titleCase(status)} dealt ${-diff} HP.`);
          } else add(`${name(ref)} lost ${-diff} HP.`);
        }
        break;
      }
      case 'condition':
        conditions.set(member(ref), value);
        effect(`${name(ref)} is now ${conditionText(value)}.`);
        break;
      case 'switch':
        active[ref] = extra;
        add(`${trainer(ref)} sent out ${member([ref, extra]).name}.`);
        break;
      case 'item': {
        const [slot, move] = Array.isArray(target) ? target : [target];
        const who = member([ref, slot]);
        const on = move ? `${who.name}’s ${who.moves[move - 1].name}` : who.name;
        add(`${trainer(ref)} used ${item(extra).name} on ${on}.`);
        break;
      }
      case 'skip':
        add(`${name(ref)} couldn’t act.`, titleCase(value));
        break;
      case 'faint':
        add(`${name(ref)} fainted.`);
        break;
      case 'end':
        add(outcomes[ref]);
        break;
    }
  }
  return rounds.map(({ round, rows }) => `
    <h3>TURN ${pad(round)}</h3>
    ${rows.map(({ text, detail }, index) => `
      <p><b>${pad(index + 1)}</b><strong>${escape(text)}</strong>${escape(detail)}</p>
    `).join('')}
  `).join('');
}

function battleLog(history, teams, opponent, outcome, replacing) {
  const entries = historyRows(history, teams, opponent);
  const message = replacing ? 'Choose a replacement.' : 'Your turn. Choose a move.';
  return `<section class="battle-log">
    <h2>Battle log ${outcome ? badge('Final', 'finished') : badge('Live', 'live')}</h2>
    <div class="battle-history" role="log" aria-label="Battle history" tabindex="0">
      <div>${entries || `
        <h3>TURN 01</h3>
        <p><b>01</b><strong>You sent out ${escape(teams.player.members[0].name)}.</strong></p>
        <p><b>02</b><strong>${escape(opponent)} sent out ${escape(teams.opponent.members[0].name)}.</strong></p>
      `}</div>
    </div>
    <p class="hint">${outcome ? 'Battle complete.' : message}</p>
  </section>`;
}

// Slots in the OCaml JSON format are one-based, including move and bag slots.
function teamView(team) {
  const members = team.roster.map((id, index) => {
    const { name, moves, stats, types, multipliers } = species(id);
    const [hp, status, pp] = team.members[index];
    return { id, name, moves, types, multipliers, hp, maxHp: stats.hp, status, pp, slot: index + 1 };
  });
  return { ...team, members };
}

function command(action) {
  return action ? `data-command="${escape(JSON.stringify(action))}"` : 'disabled';
}

function moveCards(pokemon, actions, multipliers) {
  const struggle = actions.find(a => a.type === 'struggle');
  if (struggle) return `
    <button ${command(struggle)}>Struggle
      <span class="detail">Out of PP · 50 power</span>
    </button>`;

  return pokemon.moves.map((move, index) => {
    const action = actions.find(a => a.type === 'move' && a.slot === index + 1);
    const kind = move.element;
    const power = move.power ? `${move.power} power` : 'Status · ' + (move.description || titleCase(move.element));
    const accuracy = move.accuracy == null ? 'Always hits' : `${Math.round(move.accuracy * 100)}% accuracy`;
    const info = `${escape(power)} · ${accuracy}`;
    const effect = move.power && multipliers ? effectLabel(multipliers[kind]) : '';
    return `<button class="move" ${command(action)} title="${escape(move.description)}">
      <span>${escape(move.name)}${badge(kind, kind, typeIcon(move.element))}</span>
      ${effect ? `<span class="detail">${info}</span>` : ''}
      <span class="detail">
        ${effect || info}
        <small>${pokemon.pp[index]} / ${move.maxPp} PP</small>
      </span>
    </button>`;
  }).join('');
}

function hpSummary(pokemon) {
  if (!pokemon.hp) return 'Fainted';
  const status = pokemon.status === 'healthy' ? '' : ' · ' + statusName(pokemon.status);
  return `${pokemon.hp} / ${pokemon.maxHp} HP${status}`;
}

function switchCards(team, actions, quick) {
  return team.members.map(pokemon => {
    const { id, slot, name, hp, status } = pokemon;
    const current = team.active === slot;
    const action = actions.find(a => (a.type === 'switch' || a.type === 'replace') && a.slot === slot);
    const ready = !current && hp === pokemon.maxHp && status === 'healthy';
    const details = escape(hpSummary(pokemon));
    const icon = hp ? conditionIcon(status) : '';
    const summary = icon ? details.replace(' · ', ' · ' + icon) : details;
    if (quick) return `<button ${command(action)} ${current ? 'aria-current="true"' : ''}
        class="${hp ? '' : 'fainted'}" aria-label="${action ? 'Switch to ' : ''}${escape(name)}, ${details}">
      <span class="portrait">${art(id)}</span>
      <span>${escape(name)}<small>${ready ? 'Ready' : summary.replace(' HP', '')}</small></span>
    </button>`;
    return `<button class="switch-card" ${command(action)}>
      <span>${escape(name)}</span>
      <span class="detail">${current ? 'Active · ' : ''}${summary}</span>
      <span class="switch-art">${art(id)}</span>
    </button>`;
  }).join('');
}

function bagCards(team, actions, selected) {
  if (selected) {
    return actions.filter(a => a.type === 'item' && a.slot === selected).map(action => {
      const pokemon = team.members[action.target - 1];
      const move = pokemon.moves[action.move - 1];
      const detail = move
        ? `${move.name} · ${pokemon.pp[action.move - 1]} / ${move.maxPp} PP`
        : hpSummary(pokemon);
      return `<button ${command(action)}>${escape(pokemon.name)}
        <span class="detail">${escape(detail)}</span>
      </button>`;
    }).join('');
  }

  return team.bag.map((id, index) => {
    const slot = index + 1;
    const entry = item(id);
    const available = actions.some(a => a.type === 'item' && a.slot === slot);
    const disabled = team.used.includes(slot) ? 'Used' : 'No valid target';
    return `<button data-item="${slot}" title="${escape(entry.description)}" ${available ? '' : 'disabled'}>
      <span class="battle-item">${itemArt(entry)}${escape(entry.name)}</span>
      <span class="detail">${available ? escape(entry.description) : disabled}</span>
    </button>`;
  }).join('');
}

function controls({ player: team, opponent }, { actions, difficulty }, ui, outcome, replacing) {
  const tab = replacing ? 'switch' : ui.tab || 'fight';
  const active = team.members[team.active - 1];
  const tabs = { fight: 'Fight', bag: `Bag · ${team.bag.length - team.used.length}`, switch: 'Switch' };
  let title = `What will ${active.name} do?`;
  if (replacing) title = 'Choose a replacement';
  if (ui.item) title = `Use ${item(team.bag[ui.item - 1]).name} on…`;

  if (outcome) return `<div class="battle-command">
    <h2>${outcome}</h2>
    <div>
      <button data-action="setup">New adventure</button>
      <button data-action="rematch" class="rematch">Rematch →</button>
    </div>
  </div>`;

  const multipliers = typeHelp[difficulty].moveLabels ? opponent.members[opponent.active - 1].multipliers : null;
  const choices = tab === 'fight' ? moveCards(active, actions, multipliers)
    : tab === 'bag' ? bagCards(team, actions, ui.item)
    : switchCards(team, actions, false);

  return `<div class="battle-command">
    <h2>${escape(title)}</h2>
    ${replacing ? '' : `<div>
      ${Object.entries(tabs).map(([key, label]) => `
        <button data-tab="${key}" aria-pressed="${tab === key}">${key === 'bag' && ui.item ? '← Bag' : label}</button>
      `).join('')}
    </div>`}
  </div>
  <div class="battle-choices${tab === 'fight' ? '' : ' compact'}">${choices}</div>`;
}

function battleLabel(name) {
  const { place, role } = trainerInfo({ name });
  return role === 'Trainer' ? 'Single battle' : place + ' · Single battle';
}

function resultView(game, teams, opponent) {
  const won = game.battle.phase === 'player-won';
  const { members } = teams.player;
  const winningSide = won ? teams.player : teams.opponent;
  const remaining = members.filter(member => member.hp > 0).length;
  const winner = winningSide.members[winningSide.active - 1];
  return `<section class="battle-result ${won ? 'win' : 'loss'}" aria-labelledby="result-title">
    <div class="result-copy">
      <p>${battleLabel(opponent)}</p>
      <h1 id="result-title">${won ? 'Victory!' : 'Defeat'}</h1>
      <h2>${won ? 'You defeated' : 'You lost to'} ${escape(opponent)}</h2>
      <ul>
        <li>Turn ${pad(game.battle.round)}</li>
        <li>${escape(titleCase(game.difficulty))}</li>
        <li>${remaining} / ${members.length} remaining</li>
      </ul>
      <div>
        <button data-action="rematch" class="rematch">Rematch →</button>
        <button data-action="setup">New adventure</button>
      </div>
    </div>
    <div class="result-art" aria-hidden="true">
      <span>✦</span><span>✦</span><span>✦</span>
      ${art(winner.id)}
    </div>
  </section>
  <section class="result-team">
    <h2>${won ? 'Your winning team' : 'Your team'}</h2>
    <ul>${members.map(member => `
      <li class="${member.hp ? '' : 'knocked-out'}">
        ${art(member.id)}
        <strong>${escape(member.name)}</strong>
        <small>${member.hp ? member.hp + ' / ' + member.maxHp + ' HP' : 'Fainted'}</small>
      </li>`).join('')}
    </ul>
  </section>
  <aside class="battle-side">${battleLog(game.history, teams, opponent, true, false)}</aside>`;
}

export function battleView(game, opponentName, ui) {
  const { phase, round, player, opponent } = game.battle;
  const teams = { player: teamView(player), opponent: teamView(opponent) };
  if (phase === "player-won" || phase === "opponent-won") return resultView(game, teams, opponentName);
  const outcome = outcomes[phase];
  const replacing = phase.startsWith('replace-');
  const opponentLabel = opponentName.endsWith(' team') ? opponentName : opponentName + '’s team';
  return `
    <div class="battle-head">
      <h1><small>${battleLabel(opponentName).toUpperCase()}</small>You vs. ${escape(opponentName)}</h1>
      <span class="turn-count">TURN ${pad(round)}</span>
      <span title="${typeHelp[game.difficulty].description}">${escape(titleCase(game.difficulty))}</span>
      ${outcome ? '<button data-action="setup">Exit ↗</button>' : '<button data-action="save">Save &amp; exit &nbsp;↗</button>'}
    </div>
    <section aria-label="Battle arena">
      <div class="battlefield">
        ${fighter(teams.player, 'ally', 'Your team')}
        ${fighter(teams.opponent, 'foe', opponentLabel)}
        <b class="versus">VS</b>
      </div>
      ${controls(teams, game, ui, outcome, replacing)}
      <h2 class="team-heading" id="team-heading">Your team</h2>
      <div class="quick-switch" role="group" aria-labelledby="team-heading">
        ${switchCards(teams.player, ui.item ? [] : game.actions, true)}
      </div>
    </section>
    <aside class="battle-side">
      ${battleLog(game.history, teams, opponentName, outcome, replacing)}
      ${guide(!outcome && !replacing)}
    </aside>`;
}

export function battleClick(button, ui) {
  const data = button.dataset;
  if (data.command) return JSON.parse(data.command);
  if (data.tab) {
    ui.tab = data.tab;
    delete ui.item;
  }
  if (data.item) ui.item = Number(data.item);
}
