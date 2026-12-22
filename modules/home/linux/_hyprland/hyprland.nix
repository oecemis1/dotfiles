{
  config,
  osConfig,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  lua = lib.generators.mkLuaInline;

  # single-instance kitty still opens a new OS window per launch, so the
  # bind focuses the existing window instead of spawning another
  terminal = pkgs.writeShellScript "terminal-single" ''
    addr=$(hyprctl clients -j | ${lib.getExe pkgs.jq} -r \
      '[.[] | select(.class == "kitty" and .workspace.id > 0)] | min_by(.focusHistoryID) | .address // empty')
    if [ -n "$addr" ]; then
      hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })"
    else
      exec kitty --single-instance
    fi
  '';
  # tofi launches the entry itself: 0.56's `hyprctl dispatch` takes lua
  # syntax, so the old `| xargs hyprctl dispatch exec --` pipe is dead
  launcher = "pkill tofi || tofi-drun --drun-launch=true";

  # Dispatcher helpers rendering hl.dsp.* calls. Values are spliced into a
  # quoted Lua string, so commands must not contain `"` or `\`.
  dsp = {
    exec = cmd: lua ''hl.dsp.exec_cmd("${cmd}")'';
    close = lua "hl.dsp.window.close()";
    exit = lua "hl.dsp.exit()";
    floatToggle = lua ''hl.dsp.window.float({ action = "toggle" })'';
    fullscreen = lua "hl.dsp.window.fullscreen()";
    pseudo = lua "hl.dsp.window.pseudo()";
    layoutMsg = msg: lua ''hl.dsp.layout("${msg}")'';
    focusDir = dir: lua ''hl.dsp.focus({ direction = "${dir}" })'';
    focusLast = lua "hl.dsp.focus({ last = true })";
    focusWorkspace = ws: lua "hl.dsp.focus({ workspace = ${wsArg ws} })";
    moveToWorkspace = ws: lua "hl.dsp.window.move({ workspace = ${wsArg ws} })";
    resizeBy =
      x: y: lua "hl.dsp.window.resize({ x = ${toString x}, y = ${toString y}, relative = true })";
    drag = lua "hl.dsp.window.drag()";
    resize = lua "hl.dsp.window.resize()";
    # deferred via hl.timer per the wiki: dpms straight from a bind is
    # undefined behavior
    dpms =
      action:
      lua ''
        function()
          hl.timer(function()
            hl.dispatch(hl.dsp.dpms({ action = "${action}" }))
          end, { timeout = 500, type = "oneshot" })
        end'';
  };
  # numbered workspaces are integers; "e+1" / "special:x" stay strings
  wsArg = ws: if builtins.isInt ws then toString ws else ''"${ws}"'';

  bind = keys: dispatcher: {
    _args = [
      keys
      dispatcher
    ];
  };
  bindFlags = keys: dispatcher: flags: {
    _args = [
      keys
      dispatcher
      flags
    ];
  };
  # hardware keys belong to this machine: active on the lockscreen and
  # in every submap
  hardwareBind =
    keys: dispatcher: flags:
    bindFlags keys dispatcher (
      {
        locked = true;
        submap_universal = true;
      }
      // flags
    );

  # SUPER+1..0 focus / SUPER+SHIFT+1..0 move (workspace 10 on key 0)
  workspaceBinds = lib.concatMap (
    i:
    let
      key = toString (lib.mod i 10);
    in
    [
      (bind "SUPER + ${key}" (dsp.focusWorkspace i))
      (bind "SUPER + SHIFT + ${key}" (dsp.moveToWorkspace i))
    ]
  ) (lib.range 1 10);
in
{
  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    plugins = [ (pkgs.callPackage ../../../../pkgs/hyprglass.nix { }) ];
    # monitors.conf is written by nwg-displays in hyprlang syntax, which the
    # lua config can't source, so parse its monitor= lines ourselves. Without
    # this Hyprland falls back to scale=auto (2.0 on HiDPI panels).
    # monitors.lua remains as a hand-written per-machine escape hatch.
    extraConfig = ''
      do
        local conf = io.open(os.getenv("HOME") .. "/.config/hypr/monitors.conf", "r")
        if conf then
          for line in conf:lines() do
            local args = line:match("^%s*monitor%s*=%s*(.+)")
            if args then
              local fields = {}
              for field in args:gmatch("[^,]+") do
                fields[#fields + 1] = field:match("^%s*(.-)%s*$")
              end
              if fields[2] == "disable" then
                hl.monitor({ output = fields[1], disabled = true })
              else
                local spec = {
                  output = fields[1],
                  mode = fields[2],
                  position = fields[3],
                  scale = tonumber(fields[4]) or fields[4],
                }
                -- trailing fields are key/value pairs (transform, vrr, ...)
                for i = 5, #fields - 1, 2 do
                  spec[fields[i]] = tonumber(fields[i + 1]) or fields[i + 1]
                end
                hl.monitor(spec)
              end
            end
          end
          conf:close()
        end
      end
      pcall(require, "monitors")
      ${lib.optionalString (osConfig.networking.hostName or null == "odyssey") ''

        -- screen split: workspaces 1-2 live on the laptop panel, 3 on the
        -- external output. a projector's name is never known in advance,
        -- so ws 3 is claimed dynamically when the output appears and
        -- handed back when it leaves.
        do
          local internal = "eDP-1"
          hl.workspace_rule({ workspace = "1", monitor = internal, default = true })
          hl.workspace_rule({ workspace = "2", monitor = internal })
          hl.workspace_rule({ workspace = "3", monitor = internal })

          local function claim_external(name)
            hl.workspace_rule({ workspace = "3", monitor = name, default = true })
            -- the rule pins future focus, the move relocates what exists now
            pcall(hl.dispatch, hl.dsp.workspace.move({ workspace = 3, monitor = name }))
          end

          if hl.on then
            hl.on("monitor.added", function(m)
              if m.name ~= internal then
                claim_external(m.name)
              end
            end)
            hl.on("monitor.removed", function(m)
              if m.name ~= internal then
                hl.workspace_rule({ workspace = "3", monitor = internal })
              end
            end)
            -- config reloads don't re-fire monitor.added
            for _, m in ipairs(hl.get_monitors()) do
              if m.name ~= internal then
                claim_external(m.name)
              end
            end
          end
        end
      ''}
      if hl.plugin.hyprglass then
        local hg = hl.plugin.hyprglass
        hg.config({
          default_theme = "dark",
          default_preset = "control_center_backdrop",
          layers = { enabled = true },
        })
        hg.preset("glass", {
          glass_opacity = 1.0,
          blur_strength = 0.0,
          blur_iterations = 5,
          chromatic_aberration = 1.0,
          fresnel_strength = 0.1,
          tint_color = 0x00000000,
          contrast = 1.0,
          saturation = 1.0,
          vibrancy = 1.0,
          vibrancy_darkness = 1.0,
          dark = {
            brightness = 1.0,
          },
        })
        hg.preset("panel", {
          inherits = "glass",
          blur_strength = 0.3,
          chromatic_aberration = 0.2,
        })
        -- The backdrop is rendered first; controls sample that completed glass
        -- surface to create a true glass-on-glass stack.
        hg.preset("control_center_material", {
          glass_opacity = 1.0,
          blur_strength = 0.0,
          blur_iterations = 0,
          noise_strength = 0.0,
          chromatic_aberration = 0.0,
          tint_color = 0x00000000,
          brightness = 1.0,
          contrast = 1.0,
          saturation = 1.0,
          vibrancy = 0.0,
          vibrancy_darkness = 0.0,
          adaptive_dim = 0.0,
          adaptive_boost = 0.0,
          shape_power = 3.0,
          refraction_curve = { a = 0.7, b = 2.3, c = 5.2, d = 6.9, power = 1.0 },
          glow = { weight = 0.0, bias = 0.0, edge0 = 0.5, edge1 = -0.5 },
          dark = { brightness = 1.0 },
        })
        hg.preset("control_center_backdrop", {
          inherits = "control_center_material",
          blur_strength = 2.5,
          blur_iterations = 1,
          refraction_strength = 0.35,
          snell = {
            bezel_width = 24.0,
            glass_thickness = 36.0,
            refractive_index = 1.3,
            strength = 0.02,
          },
          rim = {
            width = 2.0,
            saturation = 1.0,
            fresnel_strength = 0.0,
            specular_strength = 0.28,
            inner_shadow_strength = 0.06,
            angle = 2.0943951023931953,
          },
        })
        hg.preset("control_center_thick_backdrop", {
          inherits = "control_center_backdrop",
          snell = {
            bezel_width = 8.0,
            glass_thickness = 32.0,
            refractive_index = 1.3,
            strength = 0.01,
          },
          rim = {
            width = 3.3333333333333335,
            saturation = 1.0,
            fresnel_strength = 0.0,
            specular_strength = 0.72,
            inner_shadow_strength = 0.28,
            angle = 2.0943951023931953,
          },
        })
        hg.preset("control_center_controls", {
          inherits = "control_center_material",
          blur_strength = 3.0,
          blur_iterations = 1,
          refraction_strength = 1.0,
          snell = {
            bezel_width = 18.0,
            glass_thickness = 32.0,
            refractive_index = 1.3,
            strength = 0.02,
          },
          rim = {
            width = 2.0,
            saturation = 1.0,
            fresnel_strength = 0.0,
            specular_strength = 0.58,
            inner_shadow_strength = 0.08,
            angle = 2.0943951023931953,
          },
        })
        hg.layer("control_center_backdrop", {
          preset = "control_center_thick_backdrop",
          mask_threshold = 0.004,
          live_blur = true,
        })
        hg.layer("control_center", {
          preset = "control_center_controls",
          mask_threshold = 0.02,
          live_blur = true,
        })
        hg.layer("waybar", { preset = "control_center_backdrop"})
        hg.preset("notification_toast", {
          inherits = "control_center_thick_backdrop",
          blur_strength = 1.0,
          snell = {
            bezel_width = 18.0,
            glass_thickness = 32.0,
            refractive_index = 1.3,
            strength = 0.02,
          },
        })
        hg.preset("notification_card", {
          inherits = "control_center_controls",
          refraction_strength = 0.65,
          snell = {
            bezel_width = 12.0,
            glass_thickness = 24.0,
            refractive_index = 1.3,
            strength = 0.02,
          },
          rim = {
            width = 1.5,
            saturation = 1.0,
            fresnel_strength = 0.0,
            specular_strength = 0.4,
            inner_shadow_strength = 0.08,
            angle = 2.0943951023931953,
          },
        })
        hg.layer("swaync-control-center-backdrop", {
          preset = "control_center_backdrop",
          mask_threshold = 0.004,
          live_blur = true,
        })
        hg.layer("swaync-control-center", {
          preset = "notification_card",
          mask_threshold = 0.02,
          live_blur = true,
        })
        hg.layer("swaync-notification-window", {
          preset = "notification_toast",
          mask_threshold = 0.004,
          live_blur = true,
        })
      end

    '';
    settings = {
      config = {
        ecosystem.no_update_news = true;

        xwayland = {
          enabled = true;
          force_zero_scaling = true;
        };

        general = {
          border_size = 1;
          gaps_in = 2;
          gaps_out = 3;
          col = {
            active_border = "rgba(${lib.removePrefix "#" config.colorScheme.colors.surface1}ff)";
            inactive_border = "rgba(1e1f2900)";
          };
          layout = "dwindle";
          extend_border_grab_area = true;
          hover_icon_on_border = true;
        };

        decoration = {
          rounding = 12;

          shadow = {
            enabled = true;
            range = 4;
            render_power = 3;
            color = "rgba(1a1a1aee)";
          };

          blur = {
            enabled = true;
            new_optimizations = true;
            ignore_opacity = false;
            noise = 0.05;
            size = 2;
            passes = 3;
          };
        };

        animations.enabled = true;

        dwindle = {
          force_split = 0;
          preserve_split = true;
          smart_split = false;
          special_scale_factor = 0.9;
          split_width_multiplier = 1.0;
          use_active_for_splits = true;
          default_split_ratio = 1.0;
        };

        master = {
          allow_small_split = false;
          special_scale_factor = 0.9;
          mfact = 0.55;
          new_status = "master";
          new_on_top = false;
          orientation = "left";
        };

        misc = {
          disable_hyprland_logo = true;
          disable_splash_rendering = true;
          mouse_move_enables_dpms = false;
          key_press_enables_dpms = true;
          focus_on_activate = true;
          allow_session_lock_restore = true;
        };
      };

      curve = [
        {
          _args = [
            "easeOutQuint"
            {
              type = "bezier";
              points = [
                [
                  0.23
                  1.0
                ]
                [
                  0.32
                  1.0
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "easeInOutCubic"
            {
              type = "bezier";
              points = [
                [
                  0.65
                  0.05
                ]
                [
                  0.36
                  1.0
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "almostLinear"
            {
              type = "bezier";
              points = [
                [
                  0.5
                  0.5
                ]
                [
                  0.75
                  1.0
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "quick"
            {
              type = "bezier";
              points = [
                [
                  0.15
                  0.0
                ]
                [
                  0.1
                  1.0
                ]
              ];
            }
          ];
        }
        # Critically damped (2*sqrt(stiffness*mass)): settles with no
        # overshoot - nothing here is momentum-driven, so no bounce.
        {
          _args = [
            "standard"
            {
              type = "spring";
              mass = 1;
              stiffness = 300;
              dampening = 34.6;
            }
          ];
        }
      ];

      # Geometry rides the spring; fades and color stay on beziers. Enter
      # and exit share a path (popin both ways), exits run quicker than
      # entrances, and windows/windowsIn share one clock so a dwindle
      # split reads as a single motion: the sibling's edge retreats while
      # the newcomer grows into the opening.
      animation = [
        {
          leaf = "global";
          enabled = true;
          speed = 3.0;
          bezier = "easeOutQuint";
        }
        # focus flips constantly; keep the border color change out of the way
        {
          leaf = "border";
          enabled = true;
          speed = 2.0;
          bezier = "easeOutQuint";
        }
        {
          leaf = "windows";
          enabled = true;
          speed = 3.0;
          spring = "standard";
        }
        # windowsMove set explicitly: left to inherit it reported speed 0,
        # so the sibling snapped to its new slot while the newcomer animated
        {
          leaf = "windowsMove";
          enabled = true;
          speed = 3.0;
          spring = "standard";
        }
        # slide = directional entrance from the nearest edge; exit mirrors it
        {
          leaf = "windowsIn";
          enabled = true;
          speed = 3.0;
          spring = "standard";
          style = "slide";
        }
        {
          leaf = "windowsOut";
          enabled = true;
          speed = 2.0;
          bezier = "easeOutQuint";
          style = "slide";
        }
        {
          leaf = "fadeIn";
          enabled = true;
          speed = 1.7;
          bezier = "almostLinear";
        }
        {
          leaf = "fadeOut";
          enabled = true;
          speed = 1.5;
          bezier = "almostLinear";
        }
        {
          leaf = "fade";
          enabled = true;
          speed = 2.5;
          bezier = "quick";
        }
        {
          leaf = "layers";
          enabled = true;
          speed = 2.5;
          bezier = "easeOutQuint";
        }
        {
          leaf = "layersIn";
          enabled = true;
          speed = 2.5;
          bezier = "easeOutQuint";
          style = "fade";
        }
        {
          leaf = "layersOut";
          enabled = true;
          speed = 2.0;
          bezier = "easeOutQuint";
          style = "fade";
        }
        {
          leaf = "fadeLayersIn";
          enabled = true;
          speed = 1.8;
          bezier = "almostLinear";
        }
        {
          leaf = "fadeLayersOut";
          enabled = true;
          speed = 1.4;
          bezier = "almostLinear";
        }
        # a 15% slide hints which way you moved; one clock for both sides
        {
          leaf = "workspaces";
          enabled = true;
          speed = 2.0;
          bezier = "easeOutQuint";
          style = "slidefade 15%";
        }
        # calculator/todo specials drop in from the top
        {
          leaf = "specialWorkspace";
          enabled = true;
          speed = 2.5;
          bezier = "easeOutQuint";
          style = "slidefadevert 15%";
        }
      ];

      window_rule = [
        {
          match = {
            class = "(?i).*hyprland.*";
          };
          workspace = "4 silent";
          no_initial_focus = true;
        }
        {
          match = {
            title = "(?i)^hyprland$";
          };
          workspace = "4 silent";
          no_initial_focus = true;
        }

        {
          match = {
            float = true;
          };
          border_size = 0;
        }

        # glass adds nothing over a fullscreen surface, just shader cost
        {
          match = {
            fullscreen = true;
          };
          tag = "+hyprglass_disabled";
        }

        # VideoBridge
        {
          match = {
            class = "^(xwaylandvideobridge)$";
          };
          workspace = "1";
          opacity = "0.0 override";
          no_anim = true;
          no_initial_focus = true;
          max_size = [
            1
            1
          ];
          no_blur = true;
          no_focus = true;
        }

        # Browser
        {
          match = {
            class = "(google-chrome)";
          };
          workspace = "1";
        }
        {
          match = {
            class = "(firefox)";
          };
          workspace = "1";
        }

        {
          match = {
            class = "^(org.gnome.Calculator)";
          };
          float = true;
        }

        {
          match = {
            class = "^(termfilechooser)$";
          };
          float = true;
        }
        {
          match = {
            title = "^(termfilechooser)$";
          };
          float = true;
          size = [
            "80%"
            "60%"
          ];
          center = true;
        }
        {
          match = {
            class = "^(kitty)$";
            initial_title = "^(kitty)$";
          };
          workspace = "2";
        }

        {
          match = {
            class = "^(org.gnome.Nautilus)";
          };
          float = true;
        }
        {
          match = {
            title = "^(my_todo)$";
          };
          float = true;
          size = [
            1380
            1011
          ];
          center = true;
          workspace = "special:todo";
        }
        {
          match = {
            title = "^(Brightness Control)$";
          };
          float = true;
          no_initial_focus = true;
          no_blur = true;
        }
        {
          match = {
            class = "^(org.pulseaudio.pavucontrol)$";
          };
          float = true;
        }

        # deep-config apps behind the wifi/bluetooth/usb bar widgets
        {
          match = {
            class = "^(nm-connection-editor)$";
          };
          float = true;
        }
        {
          match = {
            class = "^(io.github.kaii_lb.Overskride)$";
          };
          float = true;
        }
        {
          match = {
            class = "^(gnome-disks)$";
          };
          float = true;
        }
        {
          match = {
            class = "^(org.gnome.DiskUtility)$";
          };
          float = true;
        }

        # yazi browsing a usb stick, spawned by the usb menu's folder button
        {
          match = {
            initial_title = "^(usb-browse)$";
          };
          float = true;
          size = [
            "60%"
            "60%"
          ];
          center = true;
        }

        # qalculate
        {
          match = {
            class = "(qalculate-qt)";
          };
          float = true;
          workspace = "special:calculator";
        }
        {
          match = {
            class = "(io.github.Qalculate.qalculate-qt)";
          };
          float = true;
          workspace = "special:calculator";
        }

        # matplotlib
        {
          match = {
            class = "(Matplotlib)";
          };
          float = true;
        }

        # controller input never reaches the compositor's idle timer
        {
          match = {
            class = "^(vodka.exe)$";
          };
          idle_inhibit = "focus";
        }
      ];

      layer_rule =
        map
          (namespace: {
            match = { inherit namespace; };
            blur = true;
            ignore_alpha = 0.3;
          })
          [
            "waybar"
            "tofi"
          ]
        # The launcher and invisible click catcher should appear instantly.
        ++
          map
            (namespace: {
              match = { inherit namespace; };
              no_anim = true;
            })
            [
              "tofi"
              "control_center_closer"
              "swaync-control-center-closer"
            ]
        # Fade the complete panels, including their compositor-rendered glass.
        ++
          map
            (namespace: {
              match = { inherit namespace; };
              animation = "fade";
            })
            [
              "control_center_backdrop"
              "control_center"
              "swaync-control-center-backdrop"
              "swaync-control-center"
              "swaync-notification-window"
            ];

      bind = [
        (bind "SUPER + Q" dsp.close)
        (bind "CTRL + ALT + Escape" dsp.exit)
        (bind "SUPER + Escape" (dsp.exec "systemctl --user start hyprlock.service"))
        (bind "SUPER + B" (dsp.exec "pkill waybar || waybar"))
        (bind "SUPER + Tab" dsp.focusLast)

        (bind "ALT + Tab" dsp.focusLast)
        (bind "ALT + M" (dsp.focusWorkspace 1))
        (bind "ALT + COMMA" (dsp.focusWorkspace 2))
        (bind "ALT + PERIOD" (dsp.focusWorkspace 3))
        (bind "ALT + SLASH" (dsp.focusWorkspace 4))

        # Focus movement
        (bind "SUPER + h" (dsp.focusDir "left"))
        (bind "SUPER + l" (dsp.focusDir "right"))
        (bind "SUPER + j" (dsp.focusDir "up"))
        (bind "SUPER + k" (dsp.focusDir "down"))

        (bind "SUPER + E" dsp.floatToggle)
        (bind "SUPER + F" dsp.fullscreen)
        (bind "SUPER + P" dsp.pseudo)
        (bind "SUPER + O" (dsp.layoutMsg "togglesplit"))
        (bind "SUPER + S" (dsp.layoutMsg "swapsplit"))

        # Scroll through workspaces
        (bind "SUPER + mouse_down" (dsp.focusWorkspace "e+1"))
        (bind "SUPER + mouse_up" (dsp.focusWorkspace "e-1"))

        (bind "CTRL + ALT + T" (dsp.exec terminal))
        (bind "ALT + N" (dsp.exec "todo_my"))

        (bind "SUPER + SHIFT + S" (
          dsp.exec "pgrep hyprshot || hyprshot -m region -o $HOME/Pictures/Screenshots"
        ))

        # Window resizing (was binde)
        (bindFlags "SUPER + CTRL + H" (dsp.resizeBy (-20) 0) { repeating = true; })
        (bindFlags "SUPER + CTRL + J" (dsp.resizeBy 0 20) { repeating = true; })
        (bindFlags "SUPER + CTRL + K" (dsp.resizeBy 0 (-20)) { repeating = true; })
        (bindFlags "SUPER + CTRL + L" (dsp.resizeBy 20 0) { repeating = true; })

        # Launcher on bare Super tap (was bindr)
        (bindFlags "SUPER + SUPER_L" (dsp.exec launcher) { release = true; })
        (bindFlags "SUPER + SUPER_R" (dsp.exec launcher) { release = true; })

        # Media/brightness keys and the lid (was bindel/bindl)
        (hardwareBind "XF86AudioRaiseVolume" (dsp.exec "swayosd-client --output-volume +5") {
          repeating = true;
        })
        (hardwareBind "XF86AudioLowerVolume" (dsp.exec "swayosd-client --output-volume -5") {
          repeating = true;
        })
        (hardwareBind "XF86AudioMute" (dsp.exec "swayosd-client --output-volume mute-toggle") { })
        (hardwareBind "XF86AudioMicMute" (dsp.exec "swayosd-client --input-volume mute-toggle") { })
        (hardwareBind "XF86MonBrightnessUp" (dsp.exec "swayosd-client --device intel_backlight --brightness +10") { })
        (hardwareBind "XF86MonBrightnessDown" (dsp.exec "swayosd-client --device intel_backlight --brightness -10") { })
        (hardwareBind "XF86AudioNext" (dsp.exec "playerctl next") { })
        (hardwareBind "XF86AudioPause" (dsp.exec "playerctl play-pause") { })
        (hardwareBind "XF86AudioPlay" (dsp.exec "playerctl play-pause") { })
        (hardwareBind "XF86AudioPrev" (dsp.exec "playerctl previous") { })
        (hardwareBind "switch:on:Lid Switch" (dsp.dpms "disable") { })
        (hardwareBind "switch:off:Lid Switch" (dsp.dpms "enable") { })

        # Mouse move/resize (was bindm)
        (bindFlags "SUPER + mouse:272" dsp.drag { mouse = true; })
        (bindFlags "SUPER + mouse:273" dsp.resize { mouse = true; })
      ]
      ++ workspaceBinds;
    };
  };
}
