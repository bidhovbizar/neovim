-- Set the Explorer to using cd
vim.keymap.set("n", "<leader>cd", vim.cmd.Ex)

-- Set keymap to open :Lazy configuration
vim.keymap.set("n", "<leader>lz", ":Lazy<CR>", { desc = "Open Lazy plugin manager" })

-- To make <space> not respond to anything else
vim.keymap.set({ "n", "v" }, "<Space>", "<Nop>", { silent = true })

-- Easier window resizing with arrow keys
vim.keymap.set('n', '<M-Up>', ':resize +2<CR>', { silent = true })
vim.keymap.set('n', '<M-Down>', ':resize -2<CR>', { silent = true })
vim.keymap.set('n', '<M-Left>', ':vertical resize -2<CR>', { silent = true })
vim.keymap.set('n', '<M-Right>', ':vertical resize +2<CR>', { silent = true })

-- Navigate through buffers (all opened files): We use :bnext or bprev to switch to newly opened files too which :next or :prev doesn't do
vim.keymap.set('n', '<leader>bn', ':bnext<CR>', { desc = 'Next buffer' })
vim.keymap.set('n', '<leader>bp', ':bprev<CR>', { desc = 'Previous buffer' })

-- Naviagate through all the quickfix list items
vim.keymap.set('n', '<leader>qn', ':cnext<CR>', { desc = 'Next quickfix item' })
vim.keymap.set('n', '<leader>qp', ':cprev<CR>', { desc = 'Previous quickfix item' })
vim.keymap.set('n', '<leader>qN', ':cnfile<CR>', { desc = 'Next file in quickfix' })
vim.keymap.set('n', '<leader>qP', ':cpfile<CR>', { desc = 'Previous file in quickfix' })
vim.keymap.set('n', '<leader>qo', ':copen<CR>', { desc = 'Open quickfix list' })
vim.keymap.set('n', '<leader>qc', ':cclose<CR>', { desc = 'Close quickfix list' })
vim.keymap.set('n', '<leader>ql', ':clist<CR>', { desc = 'Just list quickfix items' })
vim.keymap.set('n', '<leader>qa', ':caddbuffer<CR>', { desc = 'Add buffer to quickfix list' })
vim.keymap.set('n', '<leader>qh', ':chistory<CR>', { desc = 'Show quickfix history' })


-- Toggle relative numbers
vim.keymap.set('n', '<leader>tr', function()
    vim.opt.relativenumber = not vim.opt.relativenumber:get()
    print("Relative numbers: " .. (vim.opt.relativenumber:get() and "enabled" or "disabled"))
end, { desc = "Toggle relative numbers" })

-- Toggle paste mode with status
vim.keymap.set('n', '<leader>tp', function()
    vim.opt.paste = not vim.opt.paste:get()
    print("Paste mode: " .. (vim.opt.paste:get() and "enabled" or "disabled"))
end, { desc = 'Toggle paste mode' })

-- Toggle list chars with status
vim.keymap.set('n', '<leader>tl', function()
    vim.opt.list = not vim.opt.list:get()
    print("List chars: " .. (vim.opt.list:get() and "enabled" or "disabled"))
end, { desc = 'Toggle list chars' })

-- Toggle word wrap with status
vim.keymap.set('n', '<leader>tw', function()
    vim.opt.wrap = not vim.opt.wrap:get()
    print("Word wrap: " .. (vim.opt.wrap:get() and "enabled" or "disabled"))
end, { desc = 'Toggle word wrap' })

-- Toggle scrollbind with status
vim.keymap.set('n', '<leader>ts', function()
    vim.wo.scrollbind = not vim.wo.scrollbind
    print("Scrollbind: " .. (vim.wo.scrollbind and "enabled" or "disabled"))
end, { desc = 'Toggle scrollbind for current window' })

-- Set up autocommands and keymaps
local augroup = vim.api.nvim_create_augroup("FormattersGroup", { clear = true })

-- There are 3 ways to format the code
-- 1. Using LSP formatter (if available) using :lua vim.lsp.buf.format() or <leader>lf
-- 2. Using nvim-treesitter default formatter using ==
-- 3. Using external formatters like gofmt, autopep8, shfmt using the command <M-f> as written in this file
--
-- External formatters, keyed by filetype. The buffer is piped to the tool via stdin.
-- The buffer is only replaced if the formatter succeeds, otherwise stderr is shown as an error.
local formatters = {
    go = { 'gofmt', '-e' },                                                   -- bundled with Go
    python = { 'autopep8', '--max-line-length=120', '--ignore=E129,E265', '-' }, -- pip install autopep8
    sh = { 'shfmt' },                                                         -- sudo apt install shfmt
}

local qf_title_prefix = 'Formatter: '
local qf_efm = '%f:%l:%c: %m'

-- Send formatter errors (file:line:col: msg) to the quickfix list.
-- Returns the number of entries added (0 if the output could not be parsed).
local function errors_to_quickfix(cmd, bufnr, stderr)
    local name = vim.api.nvim_buf_get_name(bufnr)
    local lines = {}
    for _, line in ipairs(vim.split(stderr, '\n', { plain = true, trimempty = true })) do
        -- Tools read from stdin report "<standard input>" instead of the real file name
        line = line:gsub('^<standard input>', function() return name end)
        table.insert(lines, line)
    end

    local valid = vim.tbl_filter(function(item) return item.valid == 1 end,
        vim.fn.getqflist({ lines = lines, efm = qf_efm }).items)
    if #valid == 0 then return 0 end

    vim.fn.setqflist({}, ' ', { title = qf_title_prefix .. cmd[1], lines = lines, efm = qf_efm })
    local win = vim.api.nvim_get_current_win()
    vim.cmd('botright cwindow') -- open only if there are errors
    if vim.api.nvim_win_is_valid(win) then vim.api.nvim_set_current_win(win) end
    return #valid
end

-- If our last error list is still showing and the file now formats fine, clear it.
local function clear_formatter_quickfix(cmd)
    local qf = vim.fn.getqflist({ title = 1 })
    if qf.title == qf_title_prefix .. cmd[1] then
        vim.fn.setqflist({}, 'r')
        vim.cmd('cclose')
    end
end

local function format_buffer(cmd)
    local bufnr = vim.api.nvim_get_current_buf()
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local input = table.concat(lines, '\n') .. '\n'

    local ok, result = pcall(function()
        return vim.system(cmd, { stdin = input, text = true }):wait()
    end)
    if not ok then
        -- e.g. the executable is not installed
        vim.notify(cmd[1] .. ' could not be run: ' .. tostring(result), vim.log.levels.ERROR)
        return
    end

    if result.code ~= 0 then
        local msg = vim.trim(result.stderr or '')
        if msg == '' then msg = 'exit code ' .. result.code end
        local count = errors_to_quickfix(cmd, bufnr, msg)
        if count > 0 then
            vim.notify(('%s failed: %d error(s) added to quickfix list'):format(cmd[1], count), vim.log.levels.ERROR)
        else
            -- Output isn't in file:line:col format, so just show it
            vim.notify(cmd[1] .. ' failed:\n' .. msg, vim.log.levels.ERROR)
        end
        return
    end

    clear_formatter_quickfix(cmd)

    local output = vim.split(result.stdout or '', '\n', { plain = true })
    if output[#output] == '' then table.remove(output) end -- drop trailing newline

    if vim.deep_equal(output, lines) then
        vim.notify(cmd[1] .. ': already formatted', vim.log.levels.INFO)
        return
    end

    local view = vim.fn.winsaveview()
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, output)
    vim.fn.winrestview(view)
end

vim.api.nvim_create_autocmd("FileType", {
    group = augroup,
    pattern = vim.tbl_keys(formatters),
    callback = function(args)
        local cmd = formatters[args.match]
        vim.keymap.set('n', '<M-f>', function() format_buffer(cmd) end,
            { buffer = args.buf, desc = 'Format buffer with ' .. cmd[1] })
    end,
})
