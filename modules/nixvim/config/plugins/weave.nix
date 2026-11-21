{ inputs, ... }: {
  kiln.nixvim.provides.plugin-weave.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "weave";
          url = "https://github.com/mbrea-c/weave.nvim";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = inputs.weave.packages."${pkgs.stdenv.hostPlatform.system}".weave.override {
              withRustMarkdown = true;
            };
          };
          settingsOptions = {
            provider = lib.mkOption {
              type = with lib.types; nullOr str;
              default = null;
              description = "Default ACP provider (e.g. \"kiro-acp\").";
            };
            # MCP servers handed to EVERY ACP provider at session creation
            # (session/new mcpServers), unless a provider sets its own. The agent
            # spawns/connects these subprocesses — this is not nvim's own MCP
            # connection. Each entry: { name, command, args, env=[{name,value}] }.
            mcp_servers = lib.mkOption {
              type =
                with lib.types;
                listOf (submodule {
                  options = {
                    name = lib.mkOption { type = str; };
                    command = lib.mkOption { type = str; };
                    args = lib.mkOption {
                      type = listOf str;
                      default = [ ];
                    };
                    env = lib.mkOption {
                      type = listOf (submodule {
                        options = {
                          name = lib.mkOption { type = str; };
                          value = lib.mkOption { type = str; };
                        };
                      });
                      default = [ ];
                    };
                  };
                });
              default = [ ];
              description = "MCP servers handed to ACP providers (agent spawns them).";
            };
          };
        })
      ];

      config = {
        plugins.weave = {
          enable = true;
          settings = {
            provider = lib.mkDefault "opencode-acp";
            view.content_visibility = "auto";
            acp_providers."codex-acp".session_defaults = {
              model = "gpt-6.2-sol";
              mode = "agent";
              collaboration_mode = "default";
              reasoning_effort = "max";
            };
            # No mcp_servers here: weave registers the clankbox server itself
            # (Session:_resolve_mcp_servers), so every provider gets this editor
            # without configuration. Listing it again under another name gets
            # BOTH -- weave only suppresses its own entry when it finds one
            # already named "clankbox".
          };
        };

        keymaps = [
          {
            mode = [ "n" ];
            key = "<leader><leader><leader>";
            action = "<cmd>Weave<CR>";
            options = {
              desc = "Toggle chat";
            };
          }
          {
            mode = [ "n" ];
            key = "<leader><leader>s";
            action = "<cmd>Weave sessions<CR>";
            options = {
              desc = "Pick a Weave session";
            };
          }
          # Inline code feedback. weave sets no keymaps for these itself: they
          # are global bindings over every buffer, so the plugin leaves them to
          # the config. Comments collect into one draft, sent from the sidebar.
          {
            mode = [ "n" ];
            key = "<leader><leader>cc";
            action.__raw = "function() require('weave.feedback').comment_line() end";
            options = {
              desc = "Comment this line";
            };
          }
          {
            mode = [ "x" ];
            key = "<leader><leader>cc";
            action.__raw = "function() require('weave.feedback').comment_selection() end";
            options = {
              desc = "Comment this selection";
            };
          }
          {
            mode = [ "n" ];
            key = "<leader><leader>ce";
            action.__raw = "function() require('weave.feedback').edit_comment() end";
            options = {
              desc = "Edit the comment here";
            };
          }
          # The other direction: the AGENT's notes on our code, left with the
          # `annotate` tool in tutor mode. Same reasoning as above -- global
          # bindings over every buffer, so weave leaves them to us. Dismissing
          # is the common one (read it, done with it), hence the short chord.
          {
            mode = [ "n" ];
            key = "<leader><leader>x";
            action.__raw = "function() require('weave').dismiss_annotation() end";
            options = {
              desc = "Dismiss the annotation here";
            };
          }
          {
            mode = [ "n" ];
            key = "<leader><leader>X";
            action.__raw = "function() require('weave').dismiss_annotations() end";
            options = {
              desc = "Dismiss all annotations";
            };
          }
          # How a batch actually reaches the tutor: the shipped preset tracks
          # edits but does NOT auto-send them, so this is the send. It takes
          # the inline comments (`;;cc`) along with the diff, in one turn --
          # "here is what I did, and here is what I want to ask about it" --
          # interrupting whatever the agent is saying. Global for the same
          # reason as the rest: you press it from the file you are editing,
          # not from the panel.
          #
          # A single capital, not a `t`-prefixed chord: anything under `;;t`
          # would make panel-local `;;t` (toggle thinking) wait out timeoutlen
          # to see whether a second key is coming.
          {
            mode = [ "n" ];
            key = "<leader><leader>F";
            action.__raw = "function() require('weave').flush() end";
            options = {
              desc = "Flush my edits + comments to the agent";
            };
          }
        ];
        custom.which-key.spec = [
          {
            __unkeyed-1 = "<leader><leader>";
            desc = "✨AI slop✨";
          }
          {
            __unkeyed-1 = "<leader><leader>c";
            desc = "code feedback";
          }
        ];
      };
    };
}
