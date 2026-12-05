# Claude Code, Anthropic's official CLI.
#
# Uses home-manager's `programs.claude-code` module, which puts
# `pkgs.claude-code` on PATH. Before this it was only ever run from an ad-hoc
# `nix-shell`, so nothing pinned it.
#
# Skills are managed: every folder in ./skills (holding a SKILL.md) is picked
# up automatically and linked as ~/.claude/skills/<name>/. This uses the
# attrset form of `skills`, which links each skill separately, so
# ~/.claude/skills itself stays a real directory the CLI can still write to
# (it keeps its own `synced/` skills there). Never switch to the path form
# (`skills = ./skills;`): it replaces the whole directory with a store symlink.
#
# `plugins` is used the same way (one link per plugin under skills/).
#
# `settings` (~/.claude/settings.json), `context` (~/.claude/CLAUDE.md),
# `mcpServers` and `lspServers` are deliberately left unset — they
# deploy read-only store symlinks into files the CLI writes to itself
# (`/config`, memory, credentials, session state). A managed settings.json
# would both fail the switch by clobbering the existing file and stop
# `/config` from being able to save. Left hand-managed.
{
  lib,
  pkgs,
  ...
}: let
  skillsDir = ./skills;
  ownSkills =
    lib.mapAttrs (name: _: skillsDir + "/${name}")
    (lib.filterAttrs (_: type: type == "directory") (builtins.readDir skillsDir));

  # Upstream skills, pinned and cherry-picked: only the listed folders are
  # linked. Read a skill before adding it here; it becomes instructions to Claude.
  pick = src: dir: names: lib.genAttrs names (name: "${src}/${dir}/${name}");

  # OCaml / OxCaml (ISC).
  ocamlSkills =
    pick (pkgs.fetchFromGitHub {
      owner = "avsm";
      repo = "ocaml-claude-marketplace";
      rev = "9a580e6e3d660ed2f9cd55ceaa64f6d1e90d4f01";
      hash = "sha256-yh0d/Qyo0dNcdDyaxnAoPhbdUfTjWKVY0xvnlgkzREs=";
    }) "plugins/ocaml-dev/skills" [
      # Not "ocaml": a catch-all repeating code-style/doc-style/result/logs/
      # cmdliner below, and racing our own ocaml-dev for every OCaml task.
      "code-style"
      "doc-style"
      "testing"
      "result"
      "effects"
      "eio"
      "logs"
      "cmdliner"
      "memtrace"
      "oxcaml"
      "review-ocaml"
    ];

  # General engineering discipline (MIT). Only the light, on-demand ones: the
  # rest of superpowers forces plans/brainstorming/subagents on every task.
  superpowersSkills =
    pick (pkgs.fetchFromGitHub {
      owner = "obra";
      repo = "superpowers";
      rev = "2ce8aa15d05bd57213e6f746f953aafb7ded7a8b";
      hash = "sha256-9+69YEdjdaDu5sWTyAbufSVcZgGD7h6wAq4nUVY2syE=";
    }) "skills" [
      "systematic-debugging"
      "verification-before-completion"
      "receiving-code-review"
    ];

  # Anthropic's official plugins (Apache-2.0), pinned.
  officialPlugins = pkgs.fetchFromGitHub {
    owner = "anthropics";
    repo = "claude-plugins-official";
    rev = "0222014ee4c005916dd3662a736fa3d0409b89ab";
    hash = "sha256-jAEvJ2Y//KgihkgK2KyQvvUqFBhuwa3VrRlS4cV/T7I=";
  };

  # Our own plugin, nothing but LSP servers: Claude gets diagnostics after each
  # edit and can jump to definitions/references instead of grepping. Bare
  # command names on purpose: they resolve on the PATH claude starts with, so a
  # `nix develop` shell or opam switch (e.g. +ox ocamllsp) wins over the global
  # servers from the emacs/ocaml/rocq modules.
  lspPlugin = pkgs.writeTextDir ".claude-plugin/plugin.json" (builtins.toJSON {
    name = "local-lsp";
    version = "1.0.0";
    description = "LSP servers for the languages used on this machine";
    lspServers = {
      ocaml = {
        command = "ocamllsp";
        extensionToLanguage = {
          ".ml" = "ocaml";
          ".mli" = "ocaml.interface";
        };
      };
      nixd = {
        command = "nixd";
        extensionToLanguage.".nix" = "nix";
      };
      clangd = {
        command = "clangd";
        args = ["--background-index"];
        extensionToLanguage = {
          ".c" = "c";
          ".h" = "c";
          ".cpp" = "cpp";
          ".cc" = "cpp";
          ".cxx" = "cpp";
          ".hpp" = "cpp";
        };
      };
      pyright = {
        command = "pyright-langserver";
        args = ["--stdio"];
        extensionToLanguage.".py" = "python";
      };
      tinymist = {
        command = "tinymist";
        extensionToLanguage.".typ" = "typst";
      };
      coq-lsp = {
        command = "coq-lsp";
        extensionToLanguage.".v" = "coq";
      };
    };
  });

  # Our own plugin, nothing but a PreToolUse hook on Bash that blocks rm -rf /,
  # mkfs, dd, curl|sh, force-push, sudo... (see danger-guard.sh). Its only
  # dependencies are pinned on PATH here.
  dangerGuard = pkgs.writeShellApplication {
    name = "claude-danger-guard";
    runtimeInputs = [pkgs.jq pkgs.gnugrep];
    # SC2016: the patterns match a literal $HOME on purpose.
    excludeShellChecks = ["SC2016"];
    text = builtins.readFile ./danger-guard.sh;
  };
  guardPlugin = pkgs.symlinkJoin {
    name = "claude-guard-plugin";
    paths = [
      (pkgs.writeTextDir ".claude-plugin/plugin.json" (builtins.toJSON {
        name = "guard";
        version = "1.0.0";
        description = "Blocks destructive or remote-execution shell commands";
      }))
      (pkgs.writeTextDir "hooks/hooks.json" (builtins.toJSON {
        hooks.PreToolUse = [
          {
            matcher = "Bash";
            hooks = [
              {
                type = "command";
                command = lib.getExe dangerGuard;
              }
            ];
          }
        ];
      }))
    ];
  };

  # A plugin can't set the status line, so this is only the command; it's wired
  # by hand in ~/.claude/settings.json (left unmanaged, see top of file):
  #   "statusLine": {"type": "command", "command": "claude-statusline"}
  statusline = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = [pkgs.jq pkgs.coreutils];
    text = builtins.readFile ./statusline.sh;
  };
in {
  home.packages = [statusline];

  # Plugins whose manifest names files by path (hooks, agents) can't go through
  # `programs.claude-code.plugins`: it wraps each plugin in a directory of
  # symlinks to the source, and Claude Code rejects those paths with "Path
  # escapes plugin directory". Linking the source directory itself keeps every
  # path inside the plugin. Same place, ~/.claude/skills/<name>, so it's still
  # loaded as a personal plugin.
  home.file = {
    # Ponytail (MIT): lazy-senior "smallest complete change" mode, on in every
    # session. Its hooks need `node` (nodejs in home.packages).
    ".claude/skills/ponytail".source = pkgs.fetchFromGitHub {
      owner = "DietrichGebert";
      repo = "ponytail";
      rev = "ebd8654c2c627f721eb8f9c0d1bd4090a29f9e10"; # v5.3.3
      hash = "sha256-5m6JW3U6EMYUg4YVLh7nRRTWGY3shrFQ0wK0bediVFc=";
    };

    # EGM (Apache-2.0): /egm-brainstorm -> /egm-draft -> /egm-review, a spec
    # written with context then reviewed by subagents that never saw the chat.
    # No hooks, only skills and agents.
    ".claude/skills/egm".source = pkgs.fetchFromGitHub {
      owner = "google";
      repo = "elephant-goldfish-model";
      rev = "d35a61db814c81aa8714aee0087464867e1b9981";
      hash = "sha256-H41PmgnhIl0CWUJNXm/D86mPPRtRq+LIvLeYqFnNXdk=";
    };
  };

  programs.claude-code = {
    enable = true;
    # Own skills last, so they win on a name clash.
    skills = ocamlSkills // superpowersSkills // ownSkills;

    # Linked as ~/.claude/skills/<name>/ and loaded as a personal plugin
    # (skills, commands, hooks), like the skills above: settings.json stays
    # untouched. Ponytail and EGM are linked by hand below instead.

    plugins.local-lsp = lspPlugin;

    # /revise-claude-md (capture a session's learnings into CLAUDE.md) and the
    # claude-md-improver skill (audit CLAUDE.md files).
    plugins.claude-md-management = "${officialPlugins}/plugins/claude-md-management";

    plugins.guard = guardPlugin;

    # Humanizer (MIT): one skill that strips AI tells from prose (READMEs,
    # commit bodies, mails). No hooks.
    plugins.humanizer = pkgs.fetchFromGitHub {
      owner = "blader";
      repo = "humanizer";
      rev = "a32f24407364c74c812b43c15926d638bee1e072";
      hash = "sha256-QlDk018RSGwHeLbPGQXSvtFpQTSsD+3pEVdaigTb3zQ=";
    };
  };
}
