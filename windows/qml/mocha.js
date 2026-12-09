.pragma library

// Catppuccin Mocha palette (what Garuda's "Mokka" theme is built on).
var crust    = "#11111b";
var mantle   = "#181825";
var base     = "#1e1e2e";
var surface0 = "#313244";
var surface1 = "#45475a";
var surface2 = "#585b70";
var overlay0 = "#6c7086";
var subtext0 = "#a6adc8";
var subtext1 = "#bac2de";
var text     = "#cdd6f4";
var lavender = "#b4befe";
var blue     = "#89b4fa";
var sapphire = "#74c7ec";
var sky      = "#89dceb";
var teal     = "#94e2d5";
var green    = "#a6e3a1";
var yellow   = "#f9e2af";
var peach    = "#fab387";
var maroon   = "#eba0ac";
var red      = "#f38ba8";
var mauve    = "#cba6f7";
var pink     = "#f5c2e7";

// UI accent for the whole project (tabs, today, highlights, focus rings, CPU pill…).
// Was mauve; now a soft grey. Change this one line to re-theme everything.
var accent   = subtext0;

// Accent for a 0..1 load value: normal accent, then peach, then red.
function loadColor(fraction, accent) {
    return fraction > 0.85 ? red : fraction > 0.65 ? peach : accent;
}

// Same idea for values where high is good (battery, signal): warn when low.
function levelColor(fraction, accent) {
    return fraction < 0.15 ? red : fraction < 0.3 ? peach : accent;
}
