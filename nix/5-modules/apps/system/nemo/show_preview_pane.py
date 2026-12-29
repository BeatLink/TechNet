"""Nemo extension that shows the preview pane once in each window, when a folder first opens in it; F7 still hides it there.

A tab dragged out into its own window has no pane until its next folder change.
"""

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Nemo", "3.0")

from gi.repository import GObject, Gtk, Nemo

PREVIEW_PANE_ACTION = "<Actions>/ShellActions/Show Hide Preview Pane"
PREVIEW_PANE_PROPERTY = "show-preview-pane"


def show_preview_pane(window):
    """Runs Nemo's own preview pane action through its shortcut, and does nothing when Nemo no longer has it."""
    if window.find_property(PREVIEW_PANE_PROPERTY) is None or window.get_property(PREVIEW_PANE_PROPERTY):
        return

    is_known, shortcut = Gtk.AccelMap.lookup_entry(PREVIEW_PANE_ACTION)

    if is_known and shortcut.accel_key:
        Gtk.accel_groups_activate(window, shortcut.accel_key, shortcut.accel_mods)


class ShowPreviewPane(GObject.GObject, Nemo.LocationWidgetProvider):
    """Receives each window from Nemo whenever a folder opens in it."""

    def get_widget(self, uri, window):
        """Shows the pane the first time a file window comes by, and adds no widget to it."""
        is_file_window = window.__gtype__.name == "NemoWindow"

        if is_file_window and not hasattr(window, "preview_pane_was_shown"):
            window.preview_pane_was_shown = True
            show_preview_pane(window)

        return None
