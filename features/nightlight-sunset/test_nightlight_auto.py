"""Tests for files/.local/bin/nightlight-auto.

Run with: python -m unittest discover features/nightlight-sunset
Expected sun times are from published almanac data for Greenwich, so the
tolerance covers the NOAA approximation plus rounding to the minute.
"""
import importlib.util
import sys
import tempfile
sys.dont_write_bytecode = True  # keep __pycache__ out of files/.local/bin, which install.sh links
import unittest
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

SCRIPT = Path(__file__).resolve().parent / "files/.local/bin/nightlight-auto"
spec = importlib.util.spec_from_file_location("nightlight_auto", SCRIPT,
                                              loader=importlib.machinery.SourceFileLoader("nightlight_auto", str(SCRIPT)))
na = importlib.util.module_from_spec(spec)
spec.loader.exec_module(na)

TZ = ZoneInfo("Europe/London")
LAT, LON = 51.48, 0.0
TOL = timedelta(minutes=5)


def at(y, m, d, hh, mm):
    return datetime(y, m, d, hh, mm, tzinfo=TZ)


class SunTimes(unittest.TestCase):
    def check(self, day, rise, set_):
        got_rise, got_set = na.sun_times(day, LAT, LON, TZ)
        self.assertAlmostEqual(got_rise, rise, delta=TOL)
        self.assertAlmostEqual(got_set, set_, delta=TOL)

    def test_summer_solstice(self):
        self.check(date(2026, 6, 21), at(2026, 6, 21, 4, 43), at(2026, 6, 21, 21, 21))

    def test_winter_solstice(self):
        self.check(date(2026, 12, 21), at(2026, 12, 21, 8, 4), at(2026, 12, 21, 15, 53))

    def test_spring_equinox(self):
        self.check(date(2026, 3, 20), at(2026, 3, 20, 6, 4), at(2026, 3, 20, 18, 13))

    def test_results_are_in_requested_zone(self):
        rise, _ = na.sun_times(date(2026, 6, 21), LAT, LON, TZ)
        self.assertEqual(rise.tzinfo, TZ)


class Decide(unittest.TestCase):
    """decide(now) -> (night, next_transition)."""

    def test_midday_is_day_and_next_is_tonights_sunset(self):
        night, nxt = na.decide(at(2026, 6, 21, 12, 0), LAT, LON)
        self.assertFalse(night)
        self.assertAlmostEqual(nxt, at(2026, 6, 21, 21, 21), delta=TOL)

    def test_before_dawn_is_night_and_next_is_todays_sunrise(self):
        night, nxt = na.decide(at(2026, 6, 21, 3, 0), LAT, LON)
        self.assertTrue(night)
        self.assertAlmostEqual(nxt, at(2026, 6, 21, 4, 43), delta=TOL)

    def test_after_dusk_is_night_and_next_is_tomorrows_sunrise(self):
        night, nxt = na.decide(at(2026, 12, 21, 22, 0), LAT, LON)
        self.assertTrue(night)
        self.assertAlmostEqual(nxt, at(2026, 12, 22, 8, 4), delta=TOL)

    def test_next_transition_is_always_in_the_future(self):
        for hour in range(24):
            now = at(2026, 9, 10, hour, 30)
            _, nxt = na.decide(now, LAT, LON)
            self.assertGreater(nxt, now, msg=f"hour {hour}")


class LoadLocation(unittest.TestCase):
    def test_reads_latitude_and_longitude(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "location"
            path.write_text("51.48 -0.5\n")
            self.assertEqual(na.load_location(path), (51.48, -0.5))

    def test_missing_file_fails_naming_the_path(self):
        with self.assertRaises(SystemExit) as cm:
            na.load_location(Path("/nonexistent/location"))
        self.assertIn("/nonexistent/location", str(cm.exception))

    def test_malformed_file_fails(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "location"
            path.write_text("somewhere\n")
            with self.assertRaises(SystemExit):
                na.load_location(path)


if __name__ == "__main__":
    unittest.main()
