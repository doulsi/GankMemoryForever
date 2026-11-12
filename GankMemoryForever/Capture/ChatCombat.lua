-- PvP combat awareness from chat messages.
-- The combat log EVENT is Blizzard-UI-only on the Forever client, but the
-- combat CHAT MESSAGES still reach addons through CHAT_MSG_* events. They tell
-- us which enemy player damaged us (sender name in arg 2) and which enemy we
-- damaged (parsed from the message text), and honor gains signal PvP kills.
-- Used for: killer attribution on deaths, a kill fallback when the victim's
-- nameplate is gone (honor gain), and name enrichment when UnitName is secret.
GMF.ChatCombat = { attackers = {}, damaged = {}, attackerClass = {} }

local ATTACKER_WINDOW = 30 -- a death is attributed to attackers within this window
local DAMAGE_WINDOW = 10   -- honor-gain kill fallback looks back this far
local PRUNE_AFTER = 300

-- incoming damage from enemy players: arg2 carries the attacker's name
local INCOMING = {
  CHAT_MSG_COMBAT_HOSTILEPLAYER_HIT = true,
  CHAT_MSG_SPELL_HOSTILEPLAYER_DAMAGE = true,
  CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE = true,
}
-- outgoing damage by the player: the victim is parsed from the message text
local OUTGOING = {
  CHAT_MSG_COMBAT_SELF_HIT = true,
  CHAT_MSG_SPELL_SELF_DAMAGE = true,
  CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE = true,
}

local function touch(map, name, t)
  name = GMF.safeName(name)
  if not name or name == "" then return end
  local me = GMF.safeName(UnitName and UnitName("player"))
  if me and name == me then return end
  map[name] = t or GMF.now()
end

-- enUS combat text, tolerant about "hit/hits" and "for N"/"N Type" styles
local function parseOutgoingTarget(msg)
  if type(msg) ~= "string" then return nil end
  return msg:match("^You [Hh]its? (.+) for")
      or msg:match("^You [Hh]its? (.+) %d")
      or msg:match("^You [Cc]rits? (.+) for")
      or msg:match("^Your .- [Hh]its? (.+) for")
      or msg:match("^Your .- [Hh]its? (.+) %d")
      or msg:match("^Your .- [Cc]rits? (.+) for")
      or msg:match("^(.+) suffers %d+ .- from [Yy]our")
end

-- fallback when the sender arg is missing/secret: "Tror Racha's Aimed Shot
-- hits you ..." / "Tror Racha hits you ..." / "You suffer N ... from X's Y."
-- returns the attacker name and, when present, the spell/attack name
local function parseIncoming(msg)
  if type(msg) ~= "string" then return nil end
  local name, spell = msg:match("^([^']+)'s (.+) [Hh]its? [Yy]ou")
  if not name then name, spell = msg:match("^([^']+)'s (.+) [Cc]rits? [Yy]ou") end
  if not name then name = msg:match("^(.-) [Hh]its? [Yy]ou") end
  if not name then name = msg:match("^(.-) [Cc]rits? [Yy]ou") end
  if not name then
    name, spell = msg:match("^You [Ss]uffers? %d+ .- from ([^']+)'s (.+)%.$")
  end
  return name, spell
end

-- offensive spell/attack name (lowercase) -> class, used to identify an
-- attacker from the damage they deal when they never had a nameplate.
-- Plain melee swings ("X hits you") carry no spell and give no class.
local SPELL_CLASS = {
  -- Hunter
  ["aimed shot"] = "Hunter", ["multi-shot"] = "Hunter", ["arcane shot"] = "Hunter",
  ["serpent sting"] = "Hunter", ["scatter shot"] = "Hunter", ["wing clip"] = "Hunter",
  ["concussive shot"] = "Hunter", ["explosive trap"] = "Hunter", ["immolation trap"] = "Hunter",
  ["freezing trap"] = "Hunter", ["wyvern sting"] = "Hunter", ["hunter's mark"] = "Hunter",
  ["rapid fire"] = "Hunter",
  -- Mage
  ["fireball"] = "Mage", ["frostbolt"] = "Mage", ["pyroblast"] = "Mage",
  ["arcane explosion"] = "Mage", ["arcane missiles"] = "Mage", ["polymorph"] = "Mage",
  ["frost nova"] = "Mage", ["blink"] = "Mage", ["combustion"] = "Mage", ["scorch"] = "Mage",
  ["counterspell"] = "Mage", ["ice block"] = "Mage", ["flamestrike"] = "Mage",
  ["blast wave"] = "Mage",
  -- Warlock
  ["shadow bolt"] = "Warlock", ["corruption"] = "Warlock", ["immolate"] = "Warlock",
  ["siphon life"] = "Warlock", ["fear"] = "Warlock", ["howl of terror"] = "Warlock",
  ["unstable affliction"] = "Warlock", ["death coil"] = "Warlock", ["soul fire"] = "Warlock",
  ["shadowburn"] = "Warlock", ["curse of agony"] = "Warlock", ["rain of fire"] = "Warlock",
  ["searing pain"] = "Warlock", ["conflagrate"] = "Warlock",
  -- Priest
  ["smite"] = "Priest", ["mind blast"] = "Priest", ["shadow word: pain"] = "Priest",
  ["mind flay"] = "Priest", ["holy fire"] = "Priest", ["psychic scream"] = "Priest",
  ["silence"] = "Priest", ["devouring plague"] = "Priest", ["holy nova"] = "Priest",
  ["mind control"] = "Priest", ["mana burn"] = "Priest",
  -- Rogue
  ["sinister strike"] = "Rogue", ["backstab"] = "Rogue", ["eviscerate"] = "Rogue",
  ["gouge"] = "Rogue", ["cheap shot"] = "Rogue", ["kidney shot"] = "Rogue",
  ["garrote"] = "Rogue", ["rupture"] = "Rogue", ["sprint"] = "Rogue", ["kick"] = "Rogue",
  ["blind"] = "Rogue", ["sap"] = "Rogue", ["hemorrhage"] = "Rogue", ["riposte"] = "Rogue",
  ["expose armor"] = "Rogue",
  -- Warrior
  ["mortal strike"] = "Warrior", ["bloodthirst"] = "Warrior", ["whirlwind"] = "Warrior",
  ["overpower"] = "Warrior", ["execute"] = "Warrior", ["hamstring"] = "Warrior",
  ["thunder clap"] = "Warrior", ["shield bash"] = "Warrior", ["pummel"] = "Warrior",
  ["intercept"] = "Warrior", ["recklessness"] = "Warrior", ["death wish"] = "Warrior",
  ["slam"] = "Warrior", ["rend"] = "Warrior",
  -- Paladin
  ["holy shock"] = "Paladin", ["judgement"] = "Paladin", ["consecration"] = "Paladin",
  ["hammer of wrath"] = "Paladin", ["seal of command"] = "Paladin", ["divine shield"] = "Paladin",
  ["blessing of protection"] = "Paladin", ["hammer of justice"] = "Paladin",
  ["repentance"] = "Paladin", ["turn undead"] = "Paladin", ["holy wrath"] = "Paladin",
  ["exorcism"] = "Paladin",
  -- Shaman
  ["lightning bolt"] = "Shaman", ["chain lightning"] = "Shaman", ["earth shock"] = "Shaman",
  ["frost shock"] = "Shaman", ["stormstrike"] = "Shaman", ["flame shock"] = "Shaman",
  ["purge"] = "Shaman", ["windfury weapon"] = "Shaman", ["grounding totem"] = "Shaman",
  ["tremor totem"] = "Shaman", ["earthbind totem"] = "Shaman", ["searing totem"] = "Shaman",
  ["magma totem"] = "Shaman",
  -- Druid
  ["moonfire"] = "Druid", ["wrath"] = "Druid", ["starfire"] = "Druid",
  ["insect swarm"] = "Druid", ["rip"] = "Druid", ["feral charge"] = "Druid",
  ["entangling roots"] = "Druid", ["hibernate"] = "Druid", ["faerie fire"] = "Druid",
  ["rake"] = "Druid", ["shred"] = "Druid", ["pounce"] = "Druid", ["bash"] = "Druid",
  ["maim"] = "Druid", ["innervate"] = "Druid", ["rejuvenation"] = "Druid",
  ["regrowth"] = "Druid",
}

function GMF.ChatCombat.classOfSpell(spell)
  if type(spell) ~= "string" or GMF.isSecret(spell) then return nil end
  return SPELL_CLASS[string.lower(spell)]
end

-- class guessed from the spells an attacker used on us (nil when unknown)
function GMF.ChatCombat.classOf(name)
  name = GMF.safeName(name)
  if not name then return nil end
  local e = GMF.ChatCombat.attackerClass[name]
  if not e then return nil end
  if GMF.now() - (e.t or 0) > PRUNE_AFTER then return nil end
  return e.class
end

function GMF.ChatCombat.onChat(event, msg, sender)
  if GMF.isSecret(msg) then msg = nil end
  if INCOMING[event] then
    local pname, spell = parseIncoming(msg)
    local name = GMF.safeName(sender) or pname
    touch(GMF.ChatCombat.attackers, name)
    local class = GMF.ChatCombat.classOfSpell(spell)
    if name and class then
      GMF.ChatCombat.attackerClass[name] = { class = class, t = GMF.now() }
    end
  elseif OUTGOING[event] then
    touch(GMF.ChatCombat.damaged, parseOutgoingTarget(msg))
  elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    GMF.ChatCombat.onHonor()
  end
end

local function latest(map, within)
  local best, bt = nil, -math.huge
  local now = GMF.now()
  for name, t in pairs(map) do
    if now - t <= (within or ATTACKER_WINDOW) and t > bt then best, bt = name, t end
  end
  return best
end

function GMF.ChatCombat.lastAttacker(within) return latest(GMF.ChatCombat.attackers, within) end
function GMF.ChatCombat.lastDamaged(within) return latest(GMF.ChatCombat.damaged, within) end

function GMF.ChatCombat.attackersWithin(within)
  local out, now = {}, GMF.now()
  for name, t in pairs(GMF.ChatCombat.attackers) do
    if now - t <= (within or ATTACKER_WINDOW) then out[#out + 1] = name end
  end
  return out
end

-- an honor gain means a PvP kill happened; if no kill was captured moments ago
-- (victim had no nameplate / was not targeted), record it now, attributed to
-- the enemy we damaged most recently
function GMF.ChatCombat.onHonor(t)
  t = t or GMF.now()
  local evs = GMF.Store.events()
  local last = evs[#evs]
  if last and last.type == "kill" and t - last.t <= 3 then return end
  GMF.recordEvent({ type = "kill", name = GMF.ChatCombat.lastDamaged(DAMAGE_WINDOW) or "", t = t })
end

function GMF.ChatCombat.prune()
  local now = GMF.now()
  for name, t in pairs(GMF.ChatCombat.attackers) do
    if now - t > PRUNE_AFTER then GMF.ChatCombat.attackers[name] = nil end
  end
  for name, t in pairs(GMF.ChatCombat.damaged) do
    if now - t > PRUNE_AFTER then GMF.ChatCombat.damaged[name] = nil end
  end
  for name, e in pairs(GMF.ChatCombat.attackerClass) do
    if now - (e.t or 0) > PRUNE_AFTER then GMF.ChatCombat.attackerClass[name] = nil end
  end
end
