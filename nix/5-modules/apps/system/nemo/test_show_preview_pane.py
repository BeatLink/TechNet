"""Tests the extension with stand-ins for Nemo and GTK: python3 -B test_show_preview_pane.py"""

import sys
import unittest
from types import SimpleNamespace
from unittest import mock

F7 = 0xFFC4
CONTROL = 0x4

# Stand-ins ------------------------------------------------------------------------------------------------------------------------------------------

gtk = mock.Mock()
repository = SimpleNamespace(
    GObject=SimpleNamespace(GObject=type("GObject", (), {})),
    Gtk=gtk,
    Nemo=SimpleNamespace(LocationWidgetProvider=type("LocationWidgetProvider", (), {})),
)

with mock.patch.dict(sys.modules, {"gi": mock.Mock(repository=repository), "gi.repository": repository}):
    import show_preview_pane as extension


class Window:
    def __init__(self, type_name="NemoWindow", is_pane_shown=False, properties=("show-preview-pane",)):
        self.__gtype__ = SimpleNamespace(name=type_name)
        self.is_pane_shown = is_pane_shown
        self.properties = properties

    def find_property(self, name):
        return name if name in self.properties else None

    def get_property(self, name):
        if name not in self.properties:
            raise TypeError(name)
        return self.is_pane_shown


def press_shortcut(window, key, modifiers):
    window.is_pane_shown = not window.is_pane_shown
    return True


# Tests ----------------------------------------------------------------------------------------------------------------------------------------------


class ShowPreviewPaneTest(unittest.TestCase):
    def setUp(self):
        gtk.reset_mock()
        gtk.accel_groups_activate.side_effect = press_shortcut
        self.set_shortcut(True, F7)
        self.provider = extension.ShowPreviewPane()

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def set_shortcut(self, is_known, key):
        gtk.AccelMap.lookup_entry.return_value = (is_known, SimpleNamespace(accel_key=key, accel_mods=CONTROL))

    def open_folder(self, window):
        self.assertIsNone(self.provider.get_widget("file:///example", window))

    # Windows ----------------------------------------------------------------------------------------------------------------------------------------

    def test_nemo_can_ask_the_extension_about_each_window(self):
        self.assertIsInstance(self.provider, repository.Nemo.LocationWidgetProvider)

    def test_each_window_gets_the_pane_when_a_folder_opens_in_it(self):
        for window in (Window(), Window()):
            self.open_folder(window)
            self.assertTrue(window.is_pane_shown)

    def test_the_shortcut_of_the_pane_action_is_run_in_the_window(self):
        window = Window()

        self.open_folder(window)

        gtk.AccelMap.lookup_entry.assert_called_once_with("<Actions>/ShellActions/Show Hide Preview Pane")
        gtk.accel_groups_activate.assert_called_once_with(window, F7, CONTROL)

    def test_hidden_pane_stays_hidden(self):
        window = Window()
        self.open_folder(window)
        window.is_pane_shown = False

        self.open_folder(window)

        self.assertFalse(window.is_pane_shown)

    def test_pane_already_shown_is_left_alone(self):
        window = Window(is_pane_shown=True)

        self.open_folder(window)

        self.assertTrue(window.is_pane_shown)

    def test_desktop_window_is_left_alone(self):
        self.open_folder(Window(type_name="NemoDesktopWindow"))

        gtk.accel_groups_activate.assert_not_called()

    # Changes in Nemo --------------------------------------------------------------------------------------------------------------------------------

    def test_nothing_happens_when_the_action_is_gone(self):
        for is_known, key in ((False, 0), (False, F7), (True, 0)):
            with self.subTest(is_known=is_known, key=key):
                self.set_shortcut(is_known, key)
                self.open_folder(Window())

        gtk.accel_groups_activate.assert_not_called()

    def test_nothing_happens_when_the_property_is_gone(self):
        self.open_folder(Window(properties=()))

        gtk.accel_groups_activate.assert_not_called()


if __name__ == "__main__":
    unittest.main()
