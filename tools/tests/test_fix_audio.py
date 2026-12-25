"""Tests for tools/fix-audio.py (loaded via importlib: the filename has a hyphen)."""

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[1] / "fix-audio.py"
FIXTURE = Path(__file__).resolve().parent / "fixtures" / "pw_dump_audio.json"


def load_tool():
    spec = importlib.util.spec_from_file_location("fix_audio", TOOL)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class SourceSelectionTests(unittest.TestCase):
    def setUp(self):
        self.fix = load_tool()
        self.nodes = self.fix.parse_nodes(json.loads(FIXTURE.read_text()))

    def test_audio_sources_are_extracted(self):
        names = sorted(s["name"] for s in self.fix.audio_sources(self.nodes))
        self.assertEqual(
            names,
            [
                "alsa_input.usb-CheapKeyboard.mono-fallback",
                "alsa_input.usb-Headset.mono-fallback",
            ],
        )

    def test_prefers_source_whose_card_also_has_a_sink(self):
        # The headset device (40) has both a sink and a source; the keyboard
        # device (41) has only a source. The headset mic must win.
        chosen = self.fix.select_preferred_source(self.nodes)
        self.assertIsNotNone(chosen)
        self.assertEqual(chosen["name"], "alsa_input.usb-Headset.mono-fallback")

    def test_prefer_substring_overrides_heuristic(self):
        chosen = self.fix.select_preferred_source(self.nodes, prefer="keyboard")
        self.assertIsNotNone(chosen)
        self.assertEqual(chosen["name"], "alsa_input.usb-CheapKeyboard.mono-fallback")

    def test_ambiguous_returns_none(self):
        # Only a capture-only source and an unrelated sink -> no headset to pick.
        nodes = [
            {"id": 1, "name": "alsa_input.kbd", "media_class": "Audio/Source", "device_id": 9, "description": "k"},
            {"id": 2, "name": "alsa_output.hdmi", "media_class": "Audio/Sink", "device_id": 8, "description": "tv"},
        ]
        self.assertIsNone(self.fix.select_preferred_source(nodes))


class RenderTests(unittest.TestCase):
    def setUp(self):
        self.fix = load_tool()

    def test_render_contains_name_priority_and_rules_section(self):
        conf = self.fix.render_mic_priority_conf("alsa_input.usb-Headset.mono-fallback", priority=2000)
        self.assertIn("monitor.alsa.rules", conf)
        self.assertIn('node.name = "alsa_input.usb-Headset.mono-fallback"', conf)
        self.assertIn("priority.session = 2000", conf)
        self.assertIn("priority.driver = 2000", conf)

    def test_render_exclude_adds_disable_rule(self):
        conf = self.fix.render_mic_priority_conf(
            "alsa_input.usb-Headset.mono-fallback", exclude=["CheapKeyboard"]
        )
        self.assertIn("node.disabled = true", conf)
        self.assertIn("CheapKeyboard", conf)


class ResetPlanTests(unittest.TestCase):
    def setUp(self):
        self.fix = load_tool()

    def test_reset_removes_leftovers_but_keeps_soft_mixer(self):
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            unit = home / ".config/systemd/user/meu-console-audio.service"
            install = home / ".local/share/meu-console/audio"
            state = home / ".config/meu-console/audio.json"
            wp = home / ".config/wireplumber/wireplumber.conf.d"
            for p in (unit.parent, install, state.parent, wp):
                p.mkdir(parents=True, exist_ok=True)
            unit.write_text("[Unit]\n")
            (install / "server.py").write_text("x")
            state.write_text("{}")
            soft = wp / "51-headset-soft-mixer.conf"
            router = wp / "53-meu-console-voice-routing.conf"
            soft.write_text("# keep me\n")
            router.write_text("# remove me\n")

            ops = self.fix.plan_reset(home)
            targets = [str(payload) for _, _, payload in ops if payload is not None]
            joined = " ".join(str(t) for t in targets)

            self.assertIn(str(unit), joined)
            self.assertIn(str(install), joined)
            self.assertIn(str(state), joined)
            self.assertIn(str(router), joined)
            self.assertNotIn(str(soft), joined)


class MicPlanIdempotencyTests(unittest.TestCase):
    def setUp(self):
        self.fix = load_tool()

    def test_second_plan_is_noop_when_already_current(self):
        name = "alsa_input.usb-Headset.mono-fallback"
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            # Materialize only the drop-in file (no system commands in tests).
            wp = home / ".config/wireplumber/wireplumber.conf.d"
            wp.mkdir(parents=True)
            (wp / "52-mic-priority.conf").write_text(self.fix.render_mic_priority_conf(name))
            ops = self.fix.plan_mic_priority(home, name)
            kinds = [kind for kind, _, _ in ops]
            self.assertNotIn("write", kinds)
            self.assertNotIn("backup", kinds)
            self.assertEqual(kinds, ["note"])

    def test_refuses_to_overwrite_hand_tuned_config_without_force(self):
        name = "alsa_input.usb-Headset.mono-fallback"
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            wp = home / ".config/wireplumber/wireplumber.conf.d"
            wp.mkdir(parents=True)
            # A hand-written config (no tool marker) must not be clobbered.
            (wp / "52-mic-priority.conf").write_text("# hand-tuned\nmonitor.alsa.rules = [ ]\n")
            ops = self.fix.plan_mic_priority(home, name)
            self.assertEqual([k for k, _, _ in ops], ["note"])
            forced = self.fix.plan_mic_priority(home, name, force=True)
            self.assertIn("write", [k for k, _, _ in forced])
            self.assertIn("backup", [k for k, _, _ in forced])


if __name__ == "__main__":
    unittest.main()
