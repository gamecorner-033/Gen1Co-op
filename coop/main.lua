local Player = require("src.world.Player")
local Game = require("src.core.Game")
local Input = require("src.core.Input")
local OverworldState = require("src.world.OverworldController")
local BattleState = require("src.battle.BattleState")
local Font = require("src.render.Font")

return function(mod)

  local is_coop_active = false
  local p2_pending_spawn = false
  local p2_instance = nil
  local current_map_id = nil

  local function deepcopy(orig)
    local copy
    if type(orig) == 'table' then
      copy = {}
      for k, v in pairs(orig) do copy[k] = deepcopy(v) end
    else
      copy = orig
    end
    return copy
  end

  -- Shared move-label truncation, used by both P1 and P2 columns so
  -- their character budgets stay in sync. Text is drawn at native
  -- resolution (no scaling — pixel fonts smear at non-integer scale
  -- factors), so the column is ~9 characters wide at this font size.
  -- A 2-char prefix ("W:") leaves 7 for the name; spaces are stripped
  -- first so two-word names like "TAIL WHIP" -> "TAILWHIP" lose as
  -- little as possible to truncation.
  local MOVE_NAME_MAXLEN = 7
  local function moveLabel(mv, data, maxLen)
    if not mv then return "-" end
    local name = data.moves[mv.id].name:gsub(" ", "")
    return string.sub(name, 1, maxLen or MOVE_NAME_MAXLEN)
  end

  -- =========================================================
  -- 1. START MENU TOGGLE 
  -- =========================================================
  mod.hooks:wrap("ui.start_menu.items", function(nextFn, game, items)
    local out = nextFn(game, items)
    if type(out) ~= "table" then return out end
    return mod.ui.insertBefore(out, "SAVE", {
      label = "CO-OP",
      onSelect = function()
        is_coop_active = not is_coop_active
        if is_coop_active then
          p2_instance = nil
          p2_pending_spawn = true
        else
          p2_instance = nil
        end
      end,
    })
  end)

  -- =========================================================
  -- 2. DYNAMIC INPUT BLOCKING (Movement Only)
  -- =========================================================
  local vanillaKeyPressed = Input.keypressed
  Input.keypressed = function(self, key)
    if is_coop_active and (key == "up" or key == "down" or key == "left" or key == "right") then
      local top = Game.stack and Game.stack:top()
      if top and top.isOverworld then return end
    end
    if vanillaKeyPressed then vanillaKeyPressed(self, key) end
  end

  local vanillaKeyReleased = Input.keyreleased
  Input.keyreleased = function(self, key)
    if is_coop_active and (key == "up" or key == "down" or key == "left" or key == "right") then
      local top = Game.stack and Game.stack:top()
      if top and top.isOverworld then return end
    end
    if vanillaKeyReleased then vanillaKeyReleased(self, key) end
  end

  -- =========================================================
  -- 3. PVP MENU & BATTLE TRIGGER
  -- =========================================================
  local vanillaInteract = OverworldState.interact
  OverworldState.interact = function(self)
    if is_coop_active and p2_instance then
      local p1 = self.player
      local fx, fy = p1:facingCell()
      
      if p2_instance.cellX == fx and p2_instance.cellY == fy then
        local Menu = require("src.ui.Menu")
        local items = {
          {
            label = "BATTLE",
            onSelect = function()
              local battle = BattleState.newTrainer(Game, "OPP_RIVAL1", 1)
              battle.is_coop_pvp = true
              battle.enemy.party = deepcopy(Game.save.party)
              
              local first_mon = nil
              for _, mon in ipairs(battle.enemy.party) do
                if mon.hp > 0 then first_mon = mon; break end
              end
              
              if first_mon then
                battle.enemy.mon = first_mon
                battle.enemy.name = first_mon.nickname or Game.data.pokemon[first_mon.species].name
                battle.enemy = BattleState.makeBattler(Game.data, first_mon, false, nil)
              end
              
              battle.onFinish = function(result)
                self:afterBattle(result, battle)
              end
              self:pushBattle(battle)
            end
          },
          { label = "CANCEL", onSelect = function() end }
        }
        Game.stack:push(Menu.new(Game, items, { tx = 0, ty = 0, tw = 10, th = 8 }))
        return 
      end
    end
    return vanillaInteract(self)
  end

  -- =========================================================
  -- 4. THE BATTLE AI HIJACK
  -- Uses the documented battle.enemy_action hook instead of
  -- overwriting BattleState.vanillaEnemyAction directly, so it
  -- composes cleanly with other mods and unwinds properly when
  -- this mod is disabled.
  -- =========================================================
  mod.hooks:wrap("battle.enemy_action", function(nextFn, battle)
    if battle.is_coop_pvp then
      local locked = battle:lockedAction(battle.enemy)
      if locked then return locked end

      if battle.p2_selected_move then
        local selection = battle.p2_selected_move
        battle.p2_selected_move = nil
        return selection
      end
      return { id = "STRUGGLE", pp = 1, struggle = true }
    end
    return nextFn(battle)
  end)

  -- =========================================================
  -- 5. STADIUM HOTKEY LOGIC & DIRECT TEXT AUTO-PROGRESS
  -- =========================================================
  local vanillaBattleUpdate = BattleState.update
  BattleState.update = function(self, dt)
    if not self.is_coop_pvp then
      return vanillaBattleUpdate(self, dt)
    end

    if self.phase == "menu" then
      self.phase = "coopMoveSelect"
      
      local p1_locked = self:menuLockedAction(self.player) or self:fightLockedAction(self.player)
      self.p1_selected_move = p1_locked or nil
      self.p2_selected_move = nil
    end

    -- Direct state manipulation for seamless text auto-advancement
    if self.phase == "messages" then
      if self.current ~= self.last_current_item then
        self.last_current_item = self.current
        self.coop_text_timer = 0
      end

      if self.current and not self.current.choice then
        local cur = self.shown and self.shown[#self.shown]
        local fully_typed = cur and #cur >= #self.codes and self.lineIndex >= #self.lines
        
        if self.msgWaiting or fully_typed then
          self.coop_text_timer = (self.coop_text_timer or 0) + 1
          if self.coop_text_timer > 55 then -- comfortable reading delay
            self.coop_text_timer = 0
            if self.msgWaiting then
              self.msgWaiting = nil
              self:beginMsgLine()
            elseif fully_typed then
              self.current = nil
            end
          end
        end
      else
        self.coop_text_timer = 0
      end
    else
      self.last_current_item = nil
    end

    if self.phase == "coopMoveSelect" then
      local p1_moves = self.player.curMoves
      local p2_moves = self.enemy.curMoves
      
      local p2_locked = self:lockedAction(self.enemy)
      if p2_locked and not self.p2_selected_move then
         self.p2_selected_move = p2_locked
      end

      -- Listen for Player 1 Hotkeys (WASD)
      if not self.p1_selected_move then
        if love.keyboard.isDown("w") and p1_moves[1] and p1_moves[1].pp > 0 then self.p1_selected_move = p1_moves[1] end
        if love.keyboard.isDown("s") and p1_moves[2] and p1_moves[2].pp > 0 then self.p1_selected_move = p1_moves[2] end
        if love.keyboard.isDown("a") and p1_moves[3] and p1_moves[3].pp > 0 then self.p1_selected_move = p1_moves[3] end
        if love.keyboard.isDown("d") and p1_moves[4] and p1_moves[4].pp > 0 then self.p1_selected_move = p1_moves[4] end
        
        if not self:playerHasPP() then
           self.p1_selected_move = { id = "STRUGGLE", pp = 1, struggle = true }
        end
      end

      -- Listen for Player 2 Hotkeys (Arrow Keys)
      if not self.p2_selected_move then
        if love.keyboard.isDown("up") and p2_moves[1] and p2_moves[1].pp > 0 then self.p2_selected_move = p2_moves[1] end
        if love.keyboard.isDown("down") and p2_moves[2] and p2_moves[2].pp > 0 then self.p2_selected_move = p2_moves[2] end
        if love.keyboard.isDown("left") and p2_moves[3] and p2_moves[3].pp > 0 then self.p2_selected_move = p2_moves[3] end
        if love.keyboard.isDown("right") and p2_moves[4] and p2_moves[4].pp > 0 then self.p2_selected_move = p2_moves[4] end
        
        local p2_has_pp = false
        for _, mv in ipairs(p2_moves) do if mv.pp > 0 then p2_has_pp = true break end end
        if not p2_has_pp then
           self.p2_selected_move = { id = "STRUGGLE", pp = 1, struggle = true }
        end
      end

      if self.p1_selected_move and self.p2_selected_move then
        local action = self.p1_selected_move
        self.p1_selected_move = nil
        self:resolveTurn(action)
      end

      return
    end

    return vanillaBattleUpdate(self, dt)
  end

  -- =========================================================
  -- 6. STADIUM UI RENDERING (Clean labels, single-line move names)
  -- Drawn at native pixel-font resolution (no scaling, to keep the
  -- text solid/crisp). P1 and P2 share the same 2-char prefix width
  -- ("W:" / "U:") so both sides get the same 7-character budget for
  -- the move name; spaces are stripped from the name so two-word
  -- moves like "TAIL WHIP" lose as little as possible to truncation.
  -- =========================================================
  local vanillaDrawTextArea = BattleState.drawTextArea
  BattleState.drawTextArea = function(self)
    if self.is_coop_pvp and self.phase == "coopMoveSelect" then
      Font.drawBox(0, 12, 20, 6)
      love.graphics.setColor(0, 0, 0, 1)

      local p1_moves = self.player.curMoves
      local p2_moves = self.enemy.curMoves

      -- P1 Side (WASD)
      if not self.p1_selected_move then
        Font.draw("W:" .. moveLabel(p1_moves[1], self.data), 8, 104)
        Font.draw("S:" .. moveLabel(p1_moves[2], self.data), 8, 112)
        Font.draw("A:" .. moveLabel(p1_moves[3], self.data), 8, 120)
        Font.draw("D:" .. moveLabel(p1_moves[4], self.data), 8, 128)
      else
        Font.draw("P1 READY", 16, 116)
      end

      -- P2 Side (Arrow Keys) — single-letter to match P1's budget
      if not self.p2_selected_move then
        Font.draw("U:" .. moveLabel(p2_moves[1], self.data), 84, 104)
        Font.draw("D:" .. moveLabel(p2_moves[2], self.data), 84, 112)
        Font.draw("L:" .. moveLabel(p2_moves[3], self.data), 84, 120)
        Font.draw("R:" .. moveLabel(p2_moves[4], self.data), 84, 128)
      else
        Font.draw("P2 READY", 92, 116)
      end
      return
    end
    
    return vanillaDrawTextArea(self)
  end

  -- =========================================================
  -- 7. OVERWORLD SPAWNING & RENDERING
  -- Player.update now threads dt through to Player 2's manual
  -- update() call — previously p2_instance:update() was called with
  -- no arguments, so P2 silently got a nil dt every frame while P1
  -- got the real value.
  -- =========================================================
  local vanillaUpdate = Player.update
  Player.update = function(self, dt, ...)
    if self == p2_instance then return vanillaUpdate(self, dt, ...) end

    local landed = vanillaUpdate(self, dt, ...)
    local ow = Game.overworld

    if ow and ow.map then
      if ow.map.id ~= current_map_id then
        current_map_id = ow.map.id
        if is_coop_active then
          p2_instance = nil
          p2_pending_spawn = true
        end
      end
    end

    if landed and is_coop_active and p2_pending_spawn then
      p2_instance = Player.new(Game.data, self.cellX + 1, self.cellY, self.facing)
      p2_pending_spawn = false
    end

    if is_coop_active and p2_instance and ow and ow.map then
      local tryDir = nil
      if love.keyboard.isDown("up") then tryDir = "up"
      elseif love.keyboard.isDown("down") then tryDir = "down"
      elseif love.keyboard.isDown("left") then tryDir = "left"
      elseif love.keyboard.isDown("right") then tryDir = "right"
      end

      if tryDir then p2_instance:tryMove(tryDir, ow.map, ow.entities) end
      p2_instance:update(dt)
    end

    return landed
  end

  local vanillaDraw = Player.draw
  Player.draw = function(self, camX, camY)
    vanillaDraw(self, camX, camY)
    if is_coop_active and p2_instance and self ~= p2_instance then
      p2_instance:draw(camX, camY)
    end
  end

  local vanillaTryMove = Player.tryMove
  Player.tryMove = function(self, dir, map, entities)
    if self == p2_instance then return vanillaTryMove(self, dir, map, entities) end
    if is_coop_active and p2_instance and entities then
      local found = false
      for _, e in ipairs(entities) do
        if e == p2_instance then found = true; break end
      end
      if not found then table.insert(entities, p2_instance) end
    end
    return vanillaTryMove(self, dir, map, entities)
  end

end