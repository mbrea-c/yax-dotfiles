# Default tools; override like: make NVIM=/opt/homebrew/bin/nvim
NVIM     ?= nvim
LUALS    ?= $(shell which lua-language-server 2>/dev/null || echo "$(HOME)/.local/share/nvim/mason/bin/lua-language-server")
SELENE   ?= $(shell which selene 2>/dev/null || echo "$(HOME)/.local/share/nvim/mason/bin/selene")
STYLUA   ?= $(shell which stylua 2>/dev/null || echo "$(HOME)/.local/share/nvim/mason/bin/stylua")

PROJECT ?= lua/ tests/
LOGDIR  ?= .luals-log

.PHONY: luals selene selene-file format-check format format-file check test test-file fuzz validate install-hooks

# UI stability fuzzer. `--clean` so the orchestrator loads NO user config; each
# episode runs in its own `--clean` child nvim (spawned by tests/fuzz.lua) so a
# child SIGSEGV is observed as a signal, not a hang. Tune with env vars:
#   AGENTIC_FUZZ_SEEDS / AGENTIC_FUZZ_NSTEPS / AGENTIC_FUZZ_START
test:
	$(NVIM) --headless --clean -n -i NONE -u tests/init.lua -c "lua require('tests.runner').run()"

# Replay a recorded failure: make test-file FILE='<seed> <json-actions>'
test-file:
	$(NVIM) --headless --clean -n -i NONE -u tests/init.lua -c "lua require('tests.runner').run_file('$(FILE)')"

# Heavier sweep for local stress runs: make fuzz SEEDS=200 STEPS=300
SEEDS ?= 100
STEPS ?= 250
fuzz:
	AGENTIC_FUZZ_SEEDS=$(SEEDS) AGENTIC_FUZZ_NSTEPS=$(STEPS) \
		$(NVIM) --headless --clean -n -i NONE -u tests/init.lua -c "lua require('tests.runner').run()"

# Lua Language Server headless diagnosis report
luals:
	@VIMRUNTIME=$${VIMRUNTIME:-$$($(NVIM) --headless -i NONE -n -u NONE -c 'lua io.stdout:write(vim.env.VIMRUNTIME or "")' -c q 2>/dev/null)}; \
	if [ -z "$$VIMRUNTIME" ]; then \
		echo "Error: Could not determine VIMRUNTIME. Check that '$(NVIM)' is on PATH and runnable" >&2; \
		exit 1; \
	fi; \
	for dir in $(PROJECT); do \
		echo "Checking $$dir..."; \
		VIMRUNTIME="$$VIMRUNTIME" "$(LUALS)" --check "$$dir" --checklevel=Warning --configpath="$(CURDIR)/.luarc.json" || exit 1; \
	done

# Selene linter
selene:
	"$(SELENE)" .

# Selene a specific file
selene-file:
	"$(SELENE)" "$(FILE)"

# StyLua formatting check
format-check:
	"$(STYLUA)" --check .

# StyLua formatting (apply)
format:
	"$(STYLUA)" .

# Format a specific file
format-file:
	"$(STYLUA)" "$(FILE)"

# Convenience aggregator, NOT to be used in the CI
check: format-check luals selene

# Run all validations with output redirection for AI agents
validate:
	@mkdir -p .local; \
	total_start=$$(date +%s); \
	start=$$(date +%s); \
	make format > .local/agentic_format_output.log 2>&1; \
	rc_format=$$?; \
	echo "format: $$rc_format (took $$(($$(date +%s) - start))s) - log: .local/agentic_format_output.log"; \
	start=$$(date +%s); \
	make luals > .local/agentic_luals_output.log 2>&1; \
	rc_luals=$$?; \
	echo "luals: $$rc_luals (took $$(($$(date +%s) - start))s) - log: .local/agentic_luals_output.log"; \
	start=$$(date +%s); \
	make selene > .local/agentic_selene_output.log 2>&1; \
	rc_selene=$$?; \
	echo "selene: $$rc_selene (took $$(($$(date +%s) - start))s) - log: .local/agentic_selene_output.log"; \
	start=$$(date +%s); \
	make test > .local/agentic_test_output.log 2>&1; \
	rc_test=$$?; \
	echo "test: $$rc_test (took $$(($$(date +%s) - start))s) - log: .local/agentic_test_output.log"; \
	echo "Total: $$(($$(date +%s) - total_start))s"; \
	if [ $$rc_format -ne 0 ] || [ $$rc_luals -ne 0 ] || [ $$rc_selene -ne 0 ] || [ $$rc_test -ne 0 ]; then \
		echo "Validation failed! Check log files for details."; \
		exit 1; \
	fi

# Install pre-commit hook locally
install-git-hooks:
	@mkdir -p .git/hooks
	@printf '%s\n' \
		'#!/bin/sh' \
		'set -e' \
		'STYLUA=$$(which stylua 2>/dev/null || echo "$$HOME/.local/share/nvim/mason/bin/stylua")' \
		'STAGED_LUA_FILES=$$(git diff --cached --name-only --diff-filter=ACM | grep "\.lua$$" || true)' \
		'if [ -n "$$STAGED_LUA_FILES" ]; then' \
		'  echo "Running stylua on staged files..."' \
		'  "$$STYLUA" $$STAGED_LUA_FILES' \
		'  git add $$STAGED_LUA_FILES' \
		'fi' \
		> .git/hooks/pre-commit
	@chmod +x .git/hooks/pre-commit
	@echo "Pre-commit hook installed successfully"
