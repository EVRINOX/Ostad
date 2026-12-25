import unittest
from tools.profile_android import describe, presents


class FrameTraceTest(unittest.TestCase):
    def test_actual_time_and_overlapping_history(self):
        first = presents("16666667\n10 0 2\n11 10000000 3\n12 30000000 4")
        last = presents("12 30000000 4\n13 90000000 5\n14 9223372036854775807 6")
        self.assertEqual(describe(first | last),
                         dict(frames=2, fps=25, p95_ms=60, p99_ms=60, over_50_ms=1))

    def test_no_data(self):
        with self.assertRaises(ValueError):
            describe(presents("permission denied"))
