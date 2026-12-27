import sys
import time
import unittest
from unittest.mock import patch

from media import Feed

# Stand-in for the screen.swift helper. It writes the same records.
HELPER = """
import sys, time
def send(data):
    sys.stdout.buffer.write(len(data).to_bytes(4) + data)
    sys.stdout.buffer.flush()
"""


class FeedTests(unittest.TestCase):
    def feed(self, code, window=None):
        feed = Feed(window, (sys.executable, "-c", HELPER + code))
        self.addCleanup(feed.close)
        return feed

    def until(self, check):
        end = time.monotonic() + 10
        while not check():
            self.assertLess(time.monotonic(), end)
            time.sleep(0.02)

    def test_newest_frame_wins_and_an_unchanged_screen_keeps_it(self):
        feed = self.feed("send(b'one'); send(b'two'); send(b''); time.sleep(60)")
        self.until(lambda: feed.grab() == b"two")
        heard = feed.heard
        self.assertEqual(feed.grab(), b"two")
        self.assertLessEqual(heard, feed.heard)
        self.assertEqual(feed.restarts, 0)

    def test_window_id_is_passed_to_the_helper(self):
        feed = self.feed("send(sys.argv[1].encode()); time.sleep(60)", "41626")
        self.assertEqual(feed.grab(), b"41626")

    def test_a_helper_that_dies_is_started_again_without_losing_the_frame(self):
        feed = self.feed("send(b'frame')")
        self.assertEqual(feed.grab(), b"frame")

        def restarted():
            self.assertEqual(feed.grab(), b"frame")
            return feed.restarts

        self.until(restarted)

    def test_a_quiet_helper_is_started_again(self):
        with patch.object(Feed, "QUIET", 0.5):
            feed = self.feed("send(b'frame'); time.sleep(60)")
            first = feed.helper
            self.until(lambda: feed.grab() and feed.restarts)
            self.assertIsNotNone(first.poll())  # the old one is gone

    def test_a_final_error_ends_the_session_with_its_reason(self):
        feed = self.feed("sys.stderr.write('The screen is locked.'); sys.exit(2)")
        with self.assertRaisesRegex(RuntimeError, "The screen is locked"):
            feed.grab()
        self.assertEqual(feed.restarts, 0)

    def test_a_stream_that_stays_lost_fails(self):
        with patch.object(Feed, "LOST", 1.5):
            feed = self.feed("sys.stderr.write('no display'); sys.exit(1)")
            with self.assertRaisesRegex(RuntimeError, "no display"):
                feed.grab()

    def test_missing_helper_says_what_to_run(self):
        with self.assertRaisesRegex(RuntimeError, "Run just install"):
            Feed(command=("/nonexistent/screen",))

    def test_close_stops_the_helper(self):
        feed = self.feed("send(b'frame'); time.sleep(60)")
        feed.grab()
        feed.close()
        self.assertIsNotNone(feed.helper.poll())


if __name__ == "__main__":
    unittest.main()
