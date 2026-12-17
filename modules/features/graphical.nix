# Reusable home-manager module: graphical desktop rice for Wayland tiling-WM
# hosts. The DankMaterialShell desktop shell, per-compositor rice (Hyprland +
# niri keybinds), declarative Discord, and graphical apps.
#
# DMS is spawned per-compositor (niri enableSpawn, Hyprland exec-once), not via
# systemd: switching compositors at the greeter leaves a stale wayland env in the
# systemd user manager, so the DMS service connects to the dead socket and
# crashes. Spawning from each compositor inherits the live WAYLAND_DISPLAY.
#
# Pairs with: homeModules.kitty (the $terminal) and homeModules.wl-kbptr (the
# Super+G binds below invoke the wl-kbptr binary) — import those alongside.
# dgop (DMS's monitoring backend) comes from nixosModules.unstable-packages on
# the host.
#
# niri's own HM module is NOT imported here: niri-flake's NixOS module injects it
# via home-manager.sharedModules on every NixOS host, and niri-flake declares
# programs.niri.finalConfig from both paths, so importing it again collides
# ("option already declared"). The only consumers of this module are NixOS hosts
# (the desktop nixosModule + inputs.niri.nixosModules.niri), which supply the niri
# HM module + config.lib.niri.actions used by programs.niri.settings below. A
# standalone home-manager config that wants this rice must import
# inputs.niri.homeModules.niri itself.
{ inputs, ... }:
{
  flake.homeModules.graphical =
    { config, lib, pkgs, ... }:
    let
      # Discord mute/deafen tag on the overlay layer, above fullscreen games,
      # shown only while a listed game (CS2) has focus.
      # The watcher reads Discord's voice state from Equibop's tray icon; see
      # _graphical/discord-voice-osd/discord-voice-state.sh.
      discordVoiceState = pkgs.writeShellApplication {
        name = "discord-voice-state";
        runtimeInputs = [
          pkgs.systemd # busctl
          pkgs.dbus # dbus-monitor
          pkgs.coreutils
        ];
        text = builtins.readFile ./_graphical/discord-voice-osd/discord-voice-state.sh;
      };
      niriFocus = pkgs.writeShellApplication {
        name = "niri-focus";
        runtimeInputs = [ pkgs.jq ]; # niri comes from the session
        text = builtins.readFile ./_graphical/discord-voice-osd/niri-focus.sh;
      };
      discordVoiceOsd = pkgs.writeTextDir "shell.qml" (
        builtins.replaceStrings
          [ "@voiceState@" "@niriFocus@" ]
          [ (lib.getExe discordVoiceState) (lib.getExe niriFocus) ]
          (builtins.readFile ./_graphical/discord-voice-osd/shell.qml)
      );
    in
    {
      imports = [
        inputs.dms.homeModules.dank-material-shell
        inputs.dms.homeModules.niri # DMS<->niri integration (keybinds/spawn)
        inputs.nixcord.homeModules.nixcord # declarative Equibop/Equicord
      ];

      # INVARIANT (HM + NixOS portal-dir mismatch -- nix-community/home-manager#7124):
      # home-manager's xdg.portal module sets NIX_XDG_DESKTOP_PORTAL_DIR to the
      # per-user profile (~/.../share/xdg-desktop-portal/portals) whenever it
      # is enabled by *any* imported HM module (here: dms/niri/nixcord pull it
      # in transitively). xdp scans only that env-var dir, so NixOS-level
      # `xdg.portal.extraPortals` -- which install into the *system* profile --
      # become invisible (`Requested gtk.portal is unrecognized`, gdbus
      # introspect shows no ScreenCast / Settings / FileChooser).
      #
      # Workaround until HM#7124 lands: mirror NixOS extraPortals at the HM
      # layer here. Any portal omitted from this list is lost. The patched
      # packages (UseIn=niri appended via nixpkgs.overlays at the NixOS layer,
      # so xdp 1.20 actually registers backends on niri) flow through because
      # `pkgs.*` here resolves to the same overlaid nixpkgs.
      xdg.portal = {
        enable = true;
        extraPortals = [
          pkgs.xdg-desktop-portal-gtk
          pkgs.xdg-desktop-portal-gnome
          pkgs.xdg-desktop-portal-wlr
        ];
      };

      # DankMaterialShell — Quickshell-based shell (bar, launcher, notifications,
      # lock, control center). Defaults pull matugen/cava/khal/wtype from stable.
      programs.dank-material-shell = {
        enable = true;
        systemd.enable = false; # spawned per-compositor instead (see file header)

        # niri: DMS owns autostart (spawn `dms run`). Its keybinds are off and
        # copied into our binds below, so the lock can follow Mod. `includes`
        # is off: it rewrites config.kdl into a wrapper of `include` nodes,
        # and niri-stable 25.08 has no `include` -- the whole config then
        # fails to parse and niri falls back to its built-in default (no DMS
        # spawn, no binds). Re-enable only on a niri that supports `include`;
        # it would also inject DMS binds/colors, which fight ours.
        niri = {
          enableKeybinds = false;
          enableSpawn = true;
          includes.enable = false;
        };

        # Bar widget for Claude's and Codex's 5-hour and weekly limits; polls
        # `k-ai-auth {claude,codex} usage --json` (homeModules.k-ai-auth). The
        # id stays claudeUsage so DMS keeps its bar placement. Only the
        # plugin files are declarative: placing it on the bar and the enabled
        # flag stay in DMS's own mutable settings.json / plugin_settings.json,
        # set once from the DMS settings UI.
        plugins.claudeUsage.src = ./_graphical/dms-plugins/claudeUsage;
      };

      # Quickshell caches compiled QML keyed on file path + mtime. Plugin files
      # come from the store (mtime 1970) behind a stable symlink path, so an
      # edited plugin keeps loading its old compiled copy. Drop the cache on
      # each activation; the shell recompiles on its next (re)start.
      home.activation.clearQuickshellQmlCache = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        run rm -rf "${config.xdg.cacheHome}/quickshell/qmlcache"
      '';

      # Vicinae owns the primary launcher shortcut; DMS spotlight remains
      # available on Mod+D. Keep its server warm so `vicinae toggle` is instant.
      programs.vicinae = {
        enable = true;
        systemd.enable = true;
      };

      # niri rice — niri ships NO default binds, so without these the session is
      # unusable (only DMS shell toggles exist). Mod = Caps Lock (see mod-key
      # below; the logo key is left to apps). niri is columnar, hence the
      # column/window split on the movement binds.
      programs.niri.settings = {
        # The NVIDIA driver (580.142+, still 595.112) can NULL-deref inside
        # nv_drm_framebuffer_create when asked to addfb2 a buffer it has no
        # memory record for. niri only addfb2's client buffers for direct
        # scanout, so compositing everything closes that path. Costs one extra
        # full-screen blit per frame for fullscreen video/games.
        debug.disable-direct-scanout = [ ];

        # Extra kdl merged in alongside the settings below. Note the
        # precedence: niri-flake emits these `include` lines at the TOP of the
        # generated config and niri is later-wins, so anything defined further
        # down in this file beats anything in an included file. Includes can
        # only fill in settings nix leaves unset.
        #
        # Paths are absolute (~) rather than relative because config.kdl is a
        # nix-store symlink, and a relative include resolves against the store
        # dir, not ~/.config/niri. `optional` means a missing file is fine.
        includes = [
          # Everything DMS generates, in its own default order. Conflicts are
          # safe: these sit above the settings below, and niri is later-wins,
          # so nix always beats DMS on any key both define (gaps, focus-ring
          # width, touchpad tap/natural-scroll, cursor theme).
          #
          # What they actually contribute is the non-overlapping half --
          # dms/colors.kdl's palette, dms/layout.kdl's rounded-corner
          # window-rule (window-rule nodes accumulate rather than override),
          # dms/input.kdl's dwt + flat accel, dms/wpblur.kdl's backdrop.
          #
          # dms/layout.kdl's `border { width 2 }` is inert here: niri's border
          # special case means a border section in an *included* file doesn't
          # enable the border, only one in the main config would. Ours stays
          # `off`. See Configuration:-Include.md#border-special-case.
          #
          # binds.kdl and cursor.kdl are currently 0 bytes -- listed so they
          # work if DMS ever starts writing them.
          #
          # dms/outputs.kdl owns the displays -- set them in DMS's display
          # panel, which persists to monitors.json and regenerates that file.
          # Do NOT also define `output` in custom.kdl: `output` is a multipart
          # section, inserted as-is without merging, and Outputs::find takes
          # the FIRST match by name -- so for outputs the earliest include
          # wins, the reverse of every merged section, and a second DP-1 block
          # further down would be silently dead config.
          { path = "~/.config/niri/dms/alttab.kdl"; }
          { path = "~/.config/niri/dms/binds.kdl"; }
          { path = "~/.config/niri/dms/colors.kdl"; }
          { path = "~/.config/niri/dms/cursor.kdl"; }
          { path = "~/.config/niri/dms/input.kdl"; }
          { path = "~/.config/niri/dms/layout.kdl"; }
          { path = "~/.config/niri/dms/outputs.kdl"; }
          { path = "~/.config/niri/dms/windowrules.kdl"; }
          { path = "~/.config/niri/dms/wpblur.kdl"; }

          # Hand-edited scratch file, deliberately outside nix. niri watches
          # included files, so saving it hot-reloads without a rebuild. Good
          # for trying settings nix doesn't set yet; anything that sticks
          # should graduate into this file.
          #
          # Kept LAST on purpose: it's the only way to beat dms/outputs.kdl,
          # which also claims DP-1. Two files owning one output is a trap --
          # if display settings start fighting, this is the first place to look.
          { path = "~/.config/niri/custom.kdl"; }
        ];

        # X11 bridge — niri is pure Wayland and ships no Xwayland. Spawn
        # xwayland-satellite so X11-only apps have a display; niri 25.05+ then
        # auto-sets DISPLAY for spawned clients. Merges with DMS's own
        # spawn-at-startup (enableSpawn) rather than replacing it.
        # niri-sidebar's daemon restacks the sidebar when one of its windows closes.
        # The Discord voice pill is its own quickshell instance, apart from DMS.
        spawn-at-startup = [
          { command = [ "xwayland-satellite" ]; }
          { command = [ "niri-sidebar" "listen" ]; }
          { command = [ (lib.getExe pkgs.quickshell) "-p" "${discordVoiceOsd}/shell.qml" ]; }
        ];

        # Mod = Caps Lock only. lv5:caps_switch makes Caps Lock the level-5
        # modifier (Mod3), which the us layout doesn't otherwise use, and
        # mod-key points niri at it. The logo key stays plain Super and passes
        # through to apps. (caps:hyper would not work: Hyper shares Mod4 with
        # Super, so niri couldn't tell the two keys apart.)
        input.mod-key = "ISO_Level5_Shift";
        input.keyboard.xkb = {
          layout = "us";
          options = "compose:rctrl,lv5:caps_switch";
        };

        # Layout tuning for the 5120x1440 G9 ultrawide.
        #
        # Center a narrow focused column so it lands with gutters either side
        # (gives a "two halves" feel without true display split). Two side-by-
        # side columns still tile normally; only single-narrow-column triggers.
        #
        # Preset widths skew small for 5120px-wide -- 0.5 = 2560px is already
        # huge. Defaults to 0.33 (~1707px), Mod+R cycles through.
        layout = {
          center-focused-column = "on-overflow";
          always-center-single-column = true;
          preset-column-widths = [
            { proportion = 0.25; } # 1280px  -- editor pane
            { proportion = 0.333; } # ~1707px -- default
            { proportion = 0.5; } # 2560px  -- "half"
            { proportion = 0.666; } # ~3413px
          ];
          default-column-width.proportion = 0.333;
        };

        # Fixed workspaces 1-9. Named workspaces persist even when empty, so
        # all nine always exist and DMS's switcher shows all nine. niri still
        # keeps its one dynamic empty workspace after them; that one can't be
        # turned off. No open-on-output: they open on whichever output is
        # first, so the module doesn't pin a monitor name.
        workspaces = lib.genAttrs (map toString (lib.range 1 9)) (_: { });

        # Per-app window rules. (A kitty 0.25 default width was G9-only and
        # niri can't match window rules by output, so it is disabled.)
        window-rules = [
          {
            # term-popup uses its own app-id; titles remain owned by the TUI.
            # New floating windows are centered by niri by default.
            matches = [{ app-id = "^term-popup$"; }];
            open-floating = true;
            open-focused = true;
            default-column-width = { fixed = 900; };
            default-window-height = { fixed = 500; };
          }
          {
            # Let floating windows shrink to niri-sidebar's slot size; apps
            # with a larger minimum otherwise overlap the stack.
            matches = [{ is-floating = true; }];
            min-width = 100;
            min-height = 100;
          }
        ];

        binds =
          with config.lib.niri.actions;
          {
            "Mod+Return".action = spawn "kitty";
            # Fallback on the logo key, in case the Caps Lock Mod breaks.
            "Super+Return".action = spawn "kitty";
            "Mod+Grave".action = spawn "kitten" "quick-access-terminal";
            "Mod+Q".action = close-window;

            "Mod+H".action = focus-column-left;
            "Mod+L".action = focus-column-right;
            # Spillover: walks windows inside the current column, then falls
            # through to the next workspace when at the top/bottom edge.
            # Mod+Page_{Up,Down} below stays as the pure workspace jump.
            "Mod+J".action = focus-window-or-workspace-down;
            "Mod+K".action = focus-window-or-workspace-up;

            "Mod+Shift+H".action = move-column-left;
            "Mod+Shift+L".action = move-column-right;
            "Mod+Shift+J".action = move-window-down-or-to-workspace-down;
            "Mod+Shift+K".action = move-window-up-or-to-workspace-up;

            "Mod+F".action = maximize-column;
            "Mod+Shift+F".action = fullscreen-window;
            # Mod+R cycles preset column widths small -> large -> wrap.
            # Mod+Shift+R cycles backwards so you don't have to wrap around
            # when you just overshot. niri v25.08+ exposes the -back variant
            # natively.
            "Mod+R".action = switch-preset-column-width;
            "Mod+Shift+R".action = switch-preset-column-width-back;
            "Mod+C".action = center-column;
            "Mod+Shift+E".action = quit;

            # Consume/expel windows across columns. A niri column is a vertical
            # stack; these merge a neighbor's window into the current column
            # (consume) or push the current window out into its own column
            # (expel). The direction-aware variants pick which based on layout.
            "Mod+BracketLeft".action = consume-or-expel-window-left;
            "Mod+BracketRight".action = consume-or-expel-window-right;

            # Vicinae is the launcher; DMS spotlight stays available on Mod+D.
            "Mod+Space" = {
              action = spawn "vicinae" "toggle";
              hotkey-overlay.title = "Toggle Vicinae Launcher";
            };
            "Mod+D".action = spawn "dms" "ipc" "spotlight" "toggle";

            # Flip DMS light/dark + mirror to xdp Settings so Firefox/Chromium
            # follow via prefers-color-scheme. Script defined in home.packages.
            "Mod+Alt+T".action = spawn "theme-toggle";

            # Hotkey cheatsheet + workspace overview -- niri built-ins.
            # (Hyprland uses `dms ipc hypr toggleBinds/toggleOverview`, which is
            # Hyprland-specific IPC; niri has native equivalents.)
            "Mod+Slash".action = show-hotkey-overlay;
            "Mod+Tab".action = toggle-overview;

            # DMS shell binds. Copied from the DMS module's enableKeybinds
            # (off above): it hardcodes the lock on Super+Alt+L, and a niri
            # bind can't be removed once another module defines it. Here the
            # lock follows Mod and the logo-key combo stays free for apps.
            "Mod+N" = {
              action = spawn "dms" "ipc" "notifications" "toggle";
              hotkey-overlay.title = "Toggle Notification Center";
            };
            "Mod+Comma" = {
              action = spawn "dms" "ipc" "settings" "toggle";
              hotkey-overlay.title = "Toggle Settings";
            };
            "Mod+P" = {
              action = spawn "dms" "ipc" "notepad" "toggle";
              hotkey-overlay.title = "Toggle Notepad";
            };
            "Mod+Alt+L" = {
              action = spawn "dms" "ipc" "lock" "lock";
              hotkey-overlay.title = "Toggle Lock Screen";
            };
            "Mod+X" = {
              action = spawn "dms" "ipc" "powermenu" "toggle";
              hotkey-overlay.title = "Toggle Power Menu";
            };
            "Mod+Alt+N" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "night" "toggle";
              hotkey-overlay.title = "Toggle Night Mode";
            };
            "Mod+V" = {
              action = spawn "dms" "ipc" "clipboard" "toggle";
              hotkey-overlay.title = "Toggle Clipboard Manager";
            };
            # The usual task-manager chord, so Mod+M can go to Discord.
            "Ctrl+Shift+Escape" = {
              action = spawn "dms" "ipc" "processlist" "toggle";
              hotkey-overlay.title = "Toggle Process List";
            };
            # Discord voice. Equibop forwards these flags to its running
            # instance (single-instance lock), so they work globally on Wayland
            # where Discord's own global keybinds can't.
            "Mod+M" = {
              action = spawn "equibop" "--toggle-mic";
              hotkey-overlay.title = "Discord: Toggle Mute";
            };
            "Mod+Shift+M" = {
              action = spawn "equibop" "--toggle-deafen";
              hotkey-overlay.title = "Discord: Toggle Deafen";
            };
            "XF86AudioRaiseVolume" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "audio" "increment" "3";
            };
            "XF86AudioLowerVolume" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "audio" "decrement" "3";
            };
            "XF86AudioMute" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "audio" "mute";
            };
            "XF86AudioMicMute" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "audio" "micmute";
            };
            "XF86MonBrightnessUp" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "brightness" "increment" "5" "";
            };
            "XF86MonBrightnessDown" = {
              allow-when-locked = true;
              action = spawn "dms" "ipc" "brightness" "decrement" "5" "";
            };
            "XF86TouchpadToggle" = {
              allow-when-locked = true;
              repeat = false;
              action = spawn "niri" "msg" "action" "toggle-touchpad";
            };

            # Screenshots -- niri-flake's DSL doesn't expose the built-in
            # screenshot actions, so spawn them through `niri msg`. Niri's UI
            # freezes the frame before you select, so hover state survives
            # (slurp's overlay steals the pointer and drops it).
            "Print".action = spawn "niri" "msg" "action" "screenshot" "--show-pointer" "false";
            # Shift+Print saves to a file and copies its path (see screenshot-file).
            "Shift+Print".action = spawn "screenshot-file";

            # wl-kbptr — keyboard-driven mouse pointer. Mod+G = tile-grid jump
            # then hjkl split (works on any app); Mod+Shift+G = opencv CV hints
            # (only useful where edge-detection finds targets).
            "Mod+G".action = spawn "wl-kbptr" "-o" "modes=tile,split";
            "Mod+Shift+G".action = spawn "wl-kbptr" "-o" "modes=floating,click";

            # niri-sidebar -- floating stack of up to 3 utility windows on the
            # right. Mod+S moves the focused window in/out (sidebar-toggle caps
            # the stack), Mod+Shift+S hides the stack to a peeking strip,
            # Mod+Ctrl+S reverses it, Mod+Alt+R restacks.
            "Mod+S".action = spawn "sidebar-toggle";
            "Mod+Shift+S".action = spawn "niri-sidebar" "toggle-visibility";
            "Mod+Ctrl+S".action = spawn "niri-sidebar" "flip";
            "Mod+Alt+R".action = spawn "niri-sidebar" "reorder";

            # Switch focus between adjacent workspaces.
            "Mod+Page_Down".action = focus-workspace-down;
            "Mod+Page_Up".action = focus-workspace-up;

            # Move the focused column to an adjacent workspace.
            "Mod+Ctrl+J".action = move-column-to-workspace-down;
            "Mod+Ctrl+K".action = move-column-to-workspace-up;
            "Mod+Ctrl+Page_Down".action = move-column-to-workspace-down;
            "Mod+Ctrl+Page_Up".action = move-column-to-workspace-up;
          }
          # Workspaces 1-9: Mod+N focuses the named workspace "N", Mod+Ctrl+N
          # moves the focused column there (matching the relative Mod+Ctrl+J/K
          # binds above), and Mod+Shift+N moves just the focused window.
          # Targeting by name rather than index keeps the binds right if a
          # workspace gets reordered (DMS drag-reorder) or sits on another
          # output. The DSL only exposes zero-argument actions as bare
          # functions; actions with an argument are set as `action.<name> = arg`.
          // builtins.listToAttrs (
            builtins.concatMap
              (i: [
                {
                  name = "Mod+${toString i}";
                  value.action.focus-workspace = toString i;
                }
                {
                  name = "Mod+Ctrl+${toString i}";
                  value.action.move-column-to-workspace = toString i;
                }
                {
                  name = "Mod+Shift+${toString i}";
                  value.action.move-window-to-workspace = toString i;
                }
              ])
              (lib.range 1 9)
          );
      };

      # Hyprland rice — the more-developed path. DMS (spawned via exec-once)
      # provides bar/launcher/notifications; keybinds call `dms ipc` for shell
      # actions and kitty for the terminal.
      wayland.windowManager.hyprland = {
        enable = true;
        # Pinned explicitly: HM 26.05 flipped this default to "lua". We're
        # still getting "hyprlang" only because home.stateVersion is below
        # 26.05, so without this the behavior would change silently whenever
        # stateVersion moves. Migrate deliberately, not as a side effect.
        configType = "hyprlang";
        settings = {
          "$mod" = "SUPER";
          "$terminal" = "kitty";
          "$menu" = "dms ipc spotlight toggle";

          exec-once = [ "dms run" ]; # spawn DMS in Hyprland's live wayland env

          # Pull DMS-written snippets into the generated hyprland.conf. Without
          # these `source` lines, DMS' settings panel writes to ~/.config/hypr/dms/
          # but Hyprland never reads them -- the resolution dropdown etc. silently
          # no-op. The dms flake exposes homeModules.niri for niri integration but
          # no equivalent homeModules.hyprland, so this wiring is by hand.
          # DMS-specific monitor rules in outputs.conf override the catch-all
          # below by output-name match (last specific rule wins per output).
          source = [
            "~/.config/hypr/dms/colors.conf"
            "~/.config/hypr/dms/cursor.conf"
            "~/.config/hypr/dms/layout.conf"
            "~/.config/hypr/dms/outputs.conf"
            "~/.config/hypr/dms/windowrules.conf"
          ];

          monitor = [ ", preferred, auto, auto" ];
          env = [
            "XCURSOR_SIZE,24"
            "HYPRCURSOR_SIZE,24"
          ];

          general = {
            gaps_in = 5;
            gaps_out = 12;
            border_size = 2;
            layout = "dwindle";
          };

          decoration = {
            rounding = 8;
            blur = {
              enabled = true;
              size = 3;
              passes = 1;
            };
          };

          # Snappy/fast animations (durations in deciseconds; default is ~7).
          animations = {
            enabled = true;
            bezier = [ "snappy, 0.05, 0.9, 0.1, 1.05" ];
            animation = [
              "windows, 1, 2, snappy"
              "windowsOut, 1, 2, snappy, popin 80%"
              "border, 1, 3, default"
              "fade, 1, 2, default"
              "workspaces, 1, 2, snappy"
            ];
          };

          input = {
            kb_layout = "us";
            kb_options = "compose:rctrl,caps:super";
            follow_mouse = 1;
            touchpad.natural_scroll = false;
          };

          bind = [
            "$mod, Return, exec, $terminal"
            "ALT, Return, exec, $terminal" # fallback
            "$mod, D, exec, $menu"
            "$mod, Q, killactive,"
            "$mod, F, togglefloating,"
            "$mod, E, togglesplit," # dwindle
            "$mod SHIFT, E, exit,"

            # Vicinae is the primary launcher; DMS spotlight stays on $mod+D.
            "$mod, Space, exec, vicinae toggle"

            # DMS shell surfaces (dms ipc <target> <function>; needs DMS running).
            "$mod, N, exec, dms ipc notifications toggle"
            "$mod, Comma, exec, dms ipc settings toggle"
            "$mod, V, exec, dms ipc clipboard toggle"
            "$mod, P, exec, dms ipc notepad toggle"
            "$mod, X, exec, dms ipc powermenu toggle"
            "$mod ALT, N, exec, dms ipc night toggle"
            "$mod ALT, L, exec, dms ipc lock lock"
            "$mod, Slash, exec, dms ipc hypr toggleBinds" # keybinds cheatsheet
            "$mod, Tab, exec, dms ipc hypr toggleOverview" # workspace overview

            # wl-kbptr — keyboard-driven mouse pointer. Super+G = tile-grid jump
            # then hjkl split (works on any app); Super+Shift+G = opencv CV hints
            # (only useful where edge-detection finds targets).
            "$mod, G, exec, wl-kbptr -o modes=tile,split"
            "$mod SHIFT, G, exec, wl-kbptr -o modes=floating,click"

            # Move focus (hjkl)
            "$mod, H, movefocus, l"
            "$mod, L, movefocus, r"
            "$mod, K, movefocus, u"
            "$mod, J, movefocus, d"

            # Move window (hjkl)
            "$mod SHIFT, H, movewindow, l"
            "$mod SHIFT, L, movewindow, r"
            "$mod SHIFT, K, movewindow, u"
            "$mod SHIFT, J, movewindow, d"

            # Scratchpad
            "$mod, S, togglespecialworkspace, magic"
            "$mod SHIFT, S, movetoworkspace, special:magic"

            # Screenshots (region -> clipboard image / file + path). On Print;
            # $mod+P is notepad.
            '', Print, exec, grim -g "$(slurp)" - | wl-copy''
            "SHIFT, Print, exec, screenshot-file"
          ]
          # Workspaces 1-10 (0 = workspace 10): switch + move-to.
          ++ builtins.concatLists (
            builtins.genList
              (
                i:
                let
                  ws = toString (i + 1);
                  key = toString (if i == 9 then 0 else i + 1);
                in
                [
                  "$mod, ${key}, workspace, ${ws}"
                  "$mod SHIFT, ${key}, movetoworkspace, ${ws}"
                ]
              ) 10
          );

          bindm = [
            "$mod, mouse:272, movewindow"
            "$mod, mouse:273, resizewindow"
          ];

          windowrulev2 = [
            "suppressevent maximize, class:.*"
          ];
        };
      };

      # niri-sidebar sizes a stack of 3: on a 1440px-tall output,
      # (1440 - 50 top - 10 bottom - 2 gaps of 10) / 3 = 453, rounded down.
      # The tool has no window limit of its own; sidebar-toggle enforces 3.
      xdg.configFile."niri-sidebar/config.toml".text = ''
        [geometry]
        width = 400
        height = 450
        gap = 10

        [margins]
        top = 50
        right = 10
        left = 10
        bottom = 10

        [interaction]
        position = "right"
        peek = 10
        focus_peek = 50
        sticky = false
      '';

      # Discord — Equibop (Vesktop fork) with Equicord, managed by nixcord. Base
      # Discord/Vencord install disabled; Equibop bundles Equicord.
      programs.nixcord = {
        enable = true;
        discord.enable = false;
        equibop.enable = true;
        # nixcord links settings.json read-only, so plugins toggled in the
        # Discord UI revert on restart: enable them here instead.
        config.plugins.volumeBooster = {
          enable = true;
          multiplier = 1.5;
        };
      };

      # Icon theme. Without a real theme installed and selected, Qt under the
      # gtk3 platform theme (what DMS's quickshell runs with) never searches
      # hicolor, so tray items that publish an icon *name* (Telegram) render
      # as the missing-texture checkerboard. Papirus inherits hicolor.
      # GTK apps read the dconf key. DMS's quickshell is not wrapped with the
      # GSettings schemas, so its GTK never sees dconf and falls back to
      # gtk-3.0/settings.ini -- hence both.
      dconf.settings."org/gnome/desktop/interface".icon-theme = "Papirus";
      xdg.configFile."gtk-3.0/settings.ini".text = ''
        [Settings]
        gtk-icon-theme-name=Papirus
        gtk-theme-name=adw-gtk3
      '';

      # App colors. On every theme change DMS writes its palette to
      # dank-colors.css in both GTK config folders, but GTK only loads gtk.css,
      # so these import it. The palette uses libadwaita's color names. GTK4 apps
      # know those natively; GTK3 apps need the adw-gtk3 theme, which uses the
      # same names. theme-toggle switches it to adw-gtk3-dark in dark mode.
      # DMS's own "Apply GTK Colors" button does this by patching a copy of the
      # theme in ~/.local/share; don't use it alongside this.
      dconf.settings."org/gnome/desktop/interface".gtk-theme = lib.mkDefault "adw-gtk3";
      xdg.configFile."gtk-3.0/gtk.css".text = ''
        @import url("dank-colors.css");
      '';
      xdg.configFile."gtk-4.0/gtk.css".text = ''
        @import url("dank-colors.css");
      '';

      # Graphical apps. Terminal + screenshot tools live at the system level
      # (nixosModules.desktop); these are the user-facing GUI set.
      home.packages = [
        pkgs.papirus-icon-theme
        pkgs.adw-gtk3
        discordVoiceState
        (pkgs.writeShellApplication {
          name = "term-popup";
          text = builtins.replaceStrings
            [ "@kitty@" ]
            [ "${pkgs.kitty}/bin/kitty" ]
            (builtins.readFile ./_graphical/term-popup.sh);
        })
        pkgs.telegram-desktop
        pkgs.spotify
        pkgs.mpv
        pkgs.zathura
        pkgs.imv
        pkgs.pavucontrol
        pkgs.pwvucontrol # PipeWire-native mixer: per-app volume and output
        pkgs.wiremix # the same in a terminal (TUI)
        pkgs.wev # xev for Wayland — debug keypress/pointer events
        pkgs.xwayland-satellite # rootless Xwayland for niri (X11-only apps)
        pkgs.niri-sidebar # floating sidebar for niri (unstable-only; binds above)

        # `niri-sidebar toggle-window`, refusing to add a 4th window. Counts
        # only tracked windows that still exist, since the state file can keep
        # ids of windows closed while the listen daemon wasn't running.
        (pkgs.writeShellApplication {
          name = "sidebar-toggle";
          runtimeInputs = [
            pkgs.niri-sidebar
            pkgs.jq
            pkgs.libnotify
          ];
          text = ''
            max=3
            state="''${XDG_CACHE_HOME:-$HOME/.cache}/niri-sidebar/state.json"
            if [ -f "$state" ]; then
              focused=$(niri msg -j focused-window | jq '.id')
              live=$(niri msg -j windows | jq '[.[].id]')
              count=$(jq --argjson id "$focused" --argjson live "$live" '
                if any(.windows[]; .id == $id) then 0
                else [.windows[] | select(.id as $i | $live | index($i))] | length
                end' "$state")
              if [ "$count" -ge "$max" ]; then
                notify-send "Sidebar full" "$max windows max; take one out with Mod+S first."
                exit 0
              fi
            fi
            exec niri-sidebar toggle-window
          '';
        })

        # Pywalfox native companion -- pipes the active wal/matugen palette into
        # Firefox so the browser chrome tracks the DMS theme switch. Install the
        # Firefox extension separately (about:addons -> "Pywalfox"); on first
        # run, `pywalfox install` to register the native messaging manifest and
        # `pywalfox update` after each `wal -i`/matugen apply. The DMS theme
        # toggle above can chain to pywalfox by adding a hook script.
        pkgs.pywalfox-native

        # theme-toggle: flip DMS light/dark via IPC, and mirror the choice
        # into dconf so xdg-desktop-portal Settings (org.freedesktop.appearance
        # color-scheme) reports it to Firefox / Chromium / libadwaita apps.
        # DMS itself does not publish appearance to the portal.
        #
        # We write via `dconf write` rather than `gsettings set` deliberately:
        # NixOS does not expose GSettings schemas globally (nixpkgs#33277), so
        # a bare `gsettings set` from an unwrapped shell errors with
        # "No schemas installed" unless the script is wrapped with
        # XDG_DATA_DIRS pointing at gsettings-desktop-schemas. `dconf write`
        # bypasses the schema lookup -- xdp-gtk reads the same dconf key for
        # its Settings impl, so the portal value updates either way.
        # `programs.dconf.enable = true` lives in modules/nixos/desktop.nix.
        #
        # We re-read `dms ipc theme getMode` after toggling because DMS's IPC
        # `toggle()` return is the *opposite* of the new state (see DMS's
        # Common/Theme.qml:1873).
        # Region screenshot to ~/pictures/screenshots, with the file's path (not
        # the image) put on the clipboard -- for pasting into tools that take a
        # path but not an image paste, like a terminal agent. Esc cancels.
        # Under niri it uses the built-in screenshot UI (frozen frame, keeps
        # hover state); elsewhere it falls back to grim + slurp.
        (pkgs.writeShellApplication {
          name = "screenshot-file";
          runtimeInputs = [
            pkgs.grim
            pkgs.slurp
            pkgs.wl-clipboard
            pkgs.libnotify
          ];
          text = ''
            dir="$HOME/pictures/screenshots"
            mkdir -p "$dir"
            file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
            if [ -n "''${NIRI_SOCKET:-}" ]; then
              # The action returns before the selection is made, so wait for
              # the file; a cancelled selection never writes one.
              niri msg action screenshot --show-pointer false --path "$file"
              for _ in $(seq 600); do
                [ -s "$file" ] && break
                sleep 0.2
              done
              [ -s "$file" ] || exit 0
              sleep 0.2 # let niri finish writing
            else
              region=$(slurp) || exit 0
              grim -g "$region" "$file"
            fi
            printf '%s' "$file" | wl-copy
            notify-send -i "$file" "Screenshot saved, path copied" "$file"
          '';
        })

        (pkgs.writeShellScriptBin "theme-toggle" ''
          set -eu
          dms ipc theme toggle >/dev/null || true
          mode=$(dms ipc theme getMode 2>/dev/null || echo "")
          case "$mode" in
            light) scheme=prefer-light gtk=adw-gtk3 ;;
            dark)  scheme=prefer-dark  gtk=adw-gtk3-dark ;;
            *) exit 0 ;;
          esac
          ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/color-scheme "'$scheme'"
          # GTK3 has no light/dark switch of its own; the theme name carries it.
          ${pkgs.dconf}/bin/dconf write /org/gnome/desktop/interface/gtk-theme "'$gtk'"
        '')
      ];
    };
}
