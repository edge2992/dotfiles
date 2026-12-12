-- IBus IME auto-switching for normal/insert mode
local M = {}

local ENGLISH = "xkb:us::eng"

-- Input method to bring back on InsertEnter (nil = IME was off)
local restore_engine = nil

local function ibus_available()
  return vim.fn.executable("ibus") == 1
end

-- Current engine name, or nil when unknown (e.g. no ibus-daemon)
local function current_engine()
  local out = vim.fn.system({ "ibus", "engine" })
  if vim.v.shell_error ~= 0 then
    return nil
  end
  local name = vim.trim(out)
  return name ~= "" and name or nil
end

local function is_input_method(engine)
  return engine ~= nil and not vim.startswith(engine, "xkb:")
end

function M.setup()
  if not ibus_available() then
    return
  end

  local group = vim.api.nvim_create_augroup("IBusIME", { clear = true })

  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    callback = function()
      local engine = current_engine()
      if engine == nil then
        return
      end
      if is_input_method(engine) then
        restore_engine = engine
        vim.fn.system({ "ibus", "engine", ENGLISH })
      else
        restore_engine = nil
      end
    end,
  })

  vim.api.nvim_create_autocmd("InsertEnter", {
    group = group,
    callback = function()
      if restore_engine then
        vim.fn.system({ "ibus", "engine", restore_engine })
        restore_engine = nil
      end
    end,
  })
end

function M.lualine_component()
  if not ibus_available() then
    return ""
  end
  return is_input_method(current_engine()) and "[JP]" or ""
end

return M
