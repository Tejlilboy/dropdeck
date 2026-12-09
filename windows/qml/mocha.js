.pragma library

// Catppuccin Mocha palette (what Garuda's "Mokka" theme is built on).
// WINDOWS ONLY: the greys below are neutral (no blue tint), built around the user's #1c1c1c
// background with #404040 outlines. The colour accents are Mocha's. When syncing from
// clock-hub/contents/ui/mocha.js, keep these greys.
var crust    = "#141414";
var mantle   = "#1c1c1c";
var base     = "#242424";
var surface0 = "#333333";
var surface1 = "#404040";
var surface2 = "#555555";
var overlay0 = "#6e6e6e";
var subtext0 = "#a8a8a8";
var subtext1 = "#c0c0c0";
var text     = "#dcdcdc";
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
