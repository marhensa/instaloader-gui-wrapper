"""Unit tests for pure helpers in the downloader/GUI/settings modules.

Run with:  .venv/bin/python -m unittest discover -s tests -v
No network access is required.
"""
import logging
import lzma
import os
import tempfile
import threading
import time
import unittest

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

import instaloader  # noqa: E402
import src.config.settings as settings_module  # noqa: E402
from src.config.settings import Settings  # noqa: E402
from src.core.downloader import DownloaderThread  # noqa: E402
from src.core.logger import FileHandlerWithFlush  # noqa: E402
from src.gui.main_window import InstaloaderGUIWrapper  # noqa: E402


class _Signal:
    def __init__(self):
        self.msgs = []

    def emit(self, *args):
        self.msgs.append(args)


class _Dummy:
    logger = logging.getLogger("test_helpers")
    log_signal = _Signal()
    is_running = True
    is_paused = False
    pause_lock = threading.Event()
    BASE_DELAY = 0.01
    CRITICAL_WAIT = 0.01


_Dummy.pause_lock.set()
_Dummy._interruptible_sleep = DownloaderThread._interruptible_sleep
_Dummy._is_complete_file = staticmethod(DownloaderThread._is_complete_file)
_Dummy._discard_incomplete_files = DownloaderThread._discard_incomplete_files
_Dummy._download_post_with_retry = DownloaderThread._download_post_with_retry
_Dummy._describe_login_error = staticmethod(DownloaderThread._describe_login_error)
_Dummy._is_transient_error = DownloaderThread._is_transient_error
_Dummy._clear_web_api_tokens = staticmethod(DownloaderThread._clear_web_api_tokens)
_Dummy.sanitize_path = DownloaderThread.sanitize_path


def _dummy():
    d = _Dummy()
    d.is_running = True
    d.is_paused = False
    d.log_signal = _Signal()
    _Dummy.pause_lock.set()
    return d


class CompleteFileTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()

    def _write(self, name, data):
        path = os.path.join(self.dir, name)
        with open(path, "wb") as fh:
            fh.write(data)
        return path

    def test_jpeg_complete_and_truncated(self):
        good = self._write("a.jpg", b"\xff\xd8" + b"\x00" * 32 + b"\xff\xd9")
        bad = self._write("b.jpg", b"\xff\xd8" + b"\x00" * 32)
        self.assertTrue(_Dummy._is_complete_file(good))
        self.assertFalse(_Dummy._is_complete_file(bad))

    def test_png_webp_mp4_headers(self):
        png_tail = bytes([0xAE, 0x42, 0x60, 0x82])
        png = self._write("a.png", b"\x89PNG\r\n\x1a\n" + b"\x00" * 32 + b"\x00\x00\x00\x00IEND" + png_tail)
        payload = b"\x00" * 20
        webp = self._write("a.webp", b"RIFF" + (len(payload) + 4).to_bytes(4, "little") + b"WEBP" + payload)
        webp_bad = self._write("b.webp", b"RIFF" + (999).to_bytes(4, "little") + b"WEBP" + payload)
        mp4 = self._write("a.mp4", b"\x00\x00\x00\x18ftypmp42" + b"\x00" * 16)
        self.assertTrue(_Dummy._is_complete_file(png))
        self.assertTrue(_Dummy._is_complete_file(webp))
        self.assertFalse(_Dummy._is_complete_file(webp_bad))
        self.assertTrue(_Dummy._is_complete_file(mp4))

    def test_empty_and_missing(self):
        empty = self._write("empty.jpg", b"")
        self.assertFalse(_Dummy._is_complete_file(empty))
        self.assertFalse(_Dummy._is_complete_file(os.path.join(self.dir, "nope.jpg")))

    def test_json_xz_valid_and_truncated(self):
        data = lzma.compress(b"hello world" * 100)
        good = self._write("a.json.xz", data)
        bad = self._write("b.json.xz", data[: len(data) // 2])
        self.assertTrue(_Dummy._is_complete_file(good))
        self.assertFalse(_Dummy._is_complete_file(bad))

    def test_discard_incomplete_files(self):
        good = self._write("keep.jpg", b"\xff\xd8" + b"\x00" * 8 + b"\xff\xd9")
        bad = self._write("drop.jpg", b"\xff\xd8" + b"\x00" * 8)
        _dummy()._discard_incomplete_files([good, bad])
        self.assertTrue(os.path.exists(good))
        self.assertFalse(os.path.exists(bad))


class InterruptibleSleepTests(unittest.TestCase):
    def test_sleeps_full_duration(self):
        d = _dummy()
        start = time.time()
        self.assertTrue(d._interruptible_sleep(0.3))
        self.assertGreaterEqual(time.time() - start, 0.25)

    def test_stopped_returns_fast(self):
        d = _dummy()
        d.is_running = False
        start = time.time()
        self.assertFalse(d._interruptible_sleep(5))
        self.assertLess(time.time() - start, 1.0)

    def test_pause_preserves_remaining(self):
        d = _dummy()
        d.is_paused = True
        _Dummy.pause_lock.clear()

        def resume():
            d.is_paused = False
            _Dummy.pause_lock.set()

        timer = threading.Timer(0.4, resume)
        timer.start()
        start = time.time()
        try:
            self.assertTrue(d._interruptible_sleep(0.2))
        finally:
            timer.cancel()
        self.assertGreaterEqual(time.time() - start, 0.5)


class _FakeL:
    def __init__(self, outcomes):
        self.outcomes = list(outcomes)
        self.calls = 0

    def download_post(self, post, target=None):
        self.calls += 1
        if self.outcomes:
            outcome = self.outcomes.pop(0)
            if outcome is not None:
                raise outcome


class PostRetryTests(unittest.TestCase):
    def test_success_first_try(self):
        fake = _FakeL([])
        self.assertTrue(_dummy()._download_post_with_retry(fake, object(), "dir"))
        self.assertEqual(fake.calls, 1)

    def test_connection_error_then_success(self):
        fake = _FakeL([instaloader.exceptions.ConnectionException("x")])
        self.assertTrue(_dummy()._download_post_with_retry(fake, object(), "dir"))
        self.assertEqual(fake.calls, 2)

    def test_rate_limit_then_success(self):
        fake = _FakeL([instaloader.exceptions.TooManyRequestsException("x")])
        self.assertTrue(_dummy()._download_post_with_retry(fake, object(), "dir"))
        self.assertEqual(fake.calls, 2)

    def test_generic_error_skips_without_long_wait(self):
        fake = _FakeL([RuntimeError("boom")])
        start = time.time()
        self.assertFalse(_dummy()._download_post_with_retry(fake, object(), "dir"))
        self.assertEqual(fake.calls, 1)
        self.assertLess(time.time() - start, 2.0)

    def test_stopped_never_calls_download(self):
        fake = _FakeL([])
        d = _dummy()
        d.is_running = False
        self.assertFalse(d._download_post_with_retry(fake, object(), "dir"))
        self.assertEqual(fake.calls, 0)


class MiscHelperTests(unittest.TestCase):
    def test_describe_login_error_empty_fail(self):
        msg = _Dummy._describe_login_error(Exception('Login error: "fail" status, message "".'))
        self.assertIn("refused this login", msg)

    def test_describe_login_error_checkpoint_passthrough(self):
        raw = "Login: Checkpoint required. Point your browser to https://example.invalid/challenge - follow the instructions, then retry."
        self.assertEqual(_Dummy._describe_login_error(Exception(raw)), raw)

    def test_describe_login_error_feedback_required(self):
        msg = _Dummy._describe_login_error(Exception('Login error: "fail" status, message "feedback_required".'))
        self.assertIn("rate-limiting", msg)

    def test_is_transient_error(self):
        self.assertTrue(_Dummy._is_transient_error(Exception("The start page did not contain the token fb_dtsg.")))
        self.assertFalse(_Dummy._is_transient_error(Exception("Login error: Wrong password.")))

    def test_sanitize_path(self):
        dummy = _dummy()
        self.assertIsNone(dummy.sanitize_path(None))
        self.assertEqual(dummy.sanitize_path("a//b\\c"), os.path.join("a", "b", "c"))


class ExtractPostIdTests(unittest.TestCase):
    def _extract(self, url):
        return InstaloaderGUIWrapper.extract_post_id(object(), url)

    def test_post_and_reel(self):
        self.assertEqual(self._extract("https://www.instagram.com/p/ABC123/"), "ABC123")
        self.assertEqual(self._extract("https://www.instagram.com/someuser/p/ABC123/"), "ABC123")
        self.assertEqual(self._extract("https://www.instagram.com/reel/XYZ789/"), "XYZ789")

    def test_story_and_highlight(self):
        self.assertEqual(self._extract("https://www.instagram.com/stories/someuser/12345/"), "someuser_12345")
        self.assertEqual(self._extract("https://www.instagram.com/stories/highlights/67890/"), "67890")

    def test_unmatched_returns_url(self):
        url = "https://example.com/nope"
        self.assertEqual(self._extract(url), url)


class SettingsRoundTripTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self._orig = (settings_module.CONFIG_DIR, settings_module.CONFIG_FILE, settings_module.CONFIG_BACKUP)
        settings_module.CONFIG_DIR = self.dir
        settings_module.CONFIG_FILE = os.path.join(self.dir, "settings.json")
        settings_module.CONFIG_BACKUP = os.path.join(self.dir, "settings.json.backup")

    def tearDown(self):
        settings_module.CONFIG_DIR, settings_module.CONFIG_FILE, settings_module.CONFIG_BACKUP = self._orig

    def test_round_trip_preserves_timing_fields(self):
        config = {"base_delay": 2.5, "long_pause_min": 7.5, "long_pause_max": 42.0}
        ok, _msg = Settings.save_settings(dict(config))
        self.assertTrue(ok)
        loaded, _msg2 = Settings.load_settings()
        self.assertIsNotNone(loaded)
        for key, value in config.items():
            self.assertEqual(loaded[key], value)


class LogRotationTests(unittest.TestCase):
    def test_handler_rotates_by_size(self):
        path = os.path.join(tempfile.mkdtemp(), "rot.log")
        handler = FileHandlerWithFlush(path, maxBytes=300, backupCount=2)
        logger = logging.getLogger("test_rotation")
        logger.setLevel(logging.INFO)
        logger.propagate = False
        logger.addHandler(handler)
        try:
            for _i in range(40):
                logger.info("x" * 100)
            handler.flush()
        finally:
            logger.removeHandler(handler)
            handler.close()
        self.assertTrue(os.path.exists(path + ".1"))


if __name__ == "__main__":
    unittest.main()
