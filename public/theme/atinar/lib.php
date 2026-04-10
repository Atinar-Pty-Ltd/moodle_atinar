<?php
// This file is part of Moodle - http://moodle.org/
//
// Moodle is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Moodle is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Moodle.  If not, see <http://www.gnu.org/licenses/>.

/**
 * Atinar theme lib — SCSS callbacks and helpers.
 *
 * @package   theme_atinar
 * @copyright 2026 Atinar Pty Ltd
 * @license   http://www.gnu.org/copyleft/gpl.html GNU GPL v3 or later
 */

defined('MOODLE_INTERNAL') || die();

/**
 * Inject Atinar brand variables before Bootstrap compiles.
 * Boost's pre_scss runs after, so admin-set brandcolor can still override.
 */
function theme_atinar_get_pre_scss($theme) {
    // Atinar brand colours (extracted from logo)
    $scss  = '$primary:            #3D8FA4;' . "\n"; // Teal — main brand colour
    $scss .= '$secondary:          #7E4E82;' . "\n"; // Purple — crosshair accent
    $scss .= '$link-color:         #3D8FA4;' . "\n";
    $scss .= '$link-hover-color:   #2d6f80;' . "\n";

    // Let Boost's pre_scss run after (handles admin-set brandcolor override)
    $scss .= theme_boost_get_pre_scss($theme);
    return $scss;
}

/**
 * Append Atinar post.scss overrides after all other SCSS.
 */
function theme_atinar_get_extra_scss($theme) {
    // Boost's extra SCSS first (handles background images etc.)
    $scss = theme_boost_get_extra_scss($theme);

    // Append our post.scss
    $post = file_get_contents(__DIR__ . '/scss/post.scss');
    return $scss . "\n" . $post;
}
