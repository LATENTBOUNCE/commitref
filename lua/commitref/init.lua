-- commitref.nvim
--
-- Replace the commit sha under the cursor with a kernel-style reference:
--   <sha> ("<subject>")
-- The sha is abbreviated to 12 characters, or longer if 12 is ambiguous.
--
-- The commit is looked up in, in order: the git repo of the current file,
-- the current working directory, then each path in opts.repos.

local M = {}

M.opts = {
  -- Extra repos to search when the commit isn't found locally
  -- (e.g. an upstream tree when writing backport commit messages).
  repos = {},
}

-- Find the hex run (7-40 chars) that contains the cursor column.
-- Returns the sha plus its 0-based start and exclusive end columns.
local function sha_under_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1 -- 1-based
  local init = 1
  while true do
    local s, e = line:find('%x+', init)
    if not s then
      return nil
    end
    if col >= s and col <= e then
      local len = e - s + 1
      -- Must be a standalone word, not part of e.g. "0x1234abcd" or "foo123"
      local before = s > 1 and line:sub(s - 1, s - 1) or ''
      local after = line:sub(e + 1, e + 1)
      if len < 7 or len > 40 or before:match '[%w_]' or after:match '[%w_]' then
        return nil
      end
      return line:sub(s, e), s - 1, e
    end
    init = e + 1
  end
end

local function candidate_repos()
  local repos = {}
  local file_dir = vim.fn.expand '%:p:h'
  if file_dir ~= '' then
    table.insert(repos, file_dir)
  end
  table.insert(repos, vim.fn.getcwd())
  for _, r in ipairs(M.opts.repos) do
    table.insert(repos, vim.fn.expand(r))
  end
  return repos
end

local function lookup(sha)
  for _, repo in ipairs(candidate_repos()) do
    if vim.fn.isdirectory(repo) == 1 then
      local res = vim.system({
        'git', '-C', repo, 'log', '-1', '--abbrev=12', '--format=%h ("%s")', sha, '--',
      }, { text = true }):wait()
      if res.code == 0 and res.stdout ~= '' then
        return vim.trim(res.stdout)
      end
    end
  end
  return nil
end

function M.replace()
  local sha, start_col, end_col = sha_under_cursor()
  if not sha then
    vim.notify('commitref: no commit sha under cursor', vim.log.levels.WARN)
    return
  end
  local ref = lookup(sha)
  if not ref then
    vim.notify('commitref: commit ' .. sha .. ' not found', vim.log.levels.ERROR)
    return
  end
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  vim.api.nvim_buf_set_text(0, row, start_col, row, end_col, { ref })
end

function M.setup(opts)
  M.opts = vim.tbl_deep_extend('force', M.opts, opts or {})
end

return M
