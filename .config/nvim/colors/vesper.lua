-- Dracula role mapping recolored with the Vesper palette. Vesper has three
-- hues, so roles share them: peach for constants, types and warnings, mint
-- for strings, gray for keywords. Functions share the green role with diff
-- additions, so they stay mint to keep added/removed lines unambiguous.
require("colorscheme-builder").apply("vesper", {
  background = "#101010",
  background_dark = "#161616",
  current_line = "#232323",
  selection = "#343434",
  foreground = "#c8c8c8",
  comment = "#6a6a6a",
  cyan = "#ffc799",
  green = "#99ffe4",
  orange = "#ffc799",
  pink = "#8b8b8b",
  purple = "#ffc799",
  red = "#ff8080",
  yellow = "#99ffe4",
})
