"""Negative checks for the ISA allowlist, request validation and real RTL cycle limit."""
import json
from pathlib import Path
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "webapp"))
from regression import BASE, post
import engine
from server import Handler, ThreadingHTTPServer

class DriverTests(unittest.TestCase):
    def test_illegal_images(self):
        # FLW, FSW, FCVT.S.W, FEQ.S, FMADD.S, reserved shift, ECALL, invalid FP rm.
        for word in (0x2007, 0x2027, 0xd0000053, 0xa0002053, 0x43,
                     0x04001013, 0x73, 0x00001053):
            with self.subTest(word=hex(word)), self.assertRaises(ValueError):
                engine.audit([word])
        with self.assertRaises(ValueError):
            engine.audit([0x13] * 1025)

    def test_invalid_input(self):
        for fields in ({"topology": 3}, {"Vt": float("nan")}, {"Rc": 0},
                       {"beta": False}, {"Re": -1}):
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                engine.pack_inputs(dict(BASE, **fields))

    def test_cpu_timeout_over_http(self):
        # Isolated driver test. A hand-written infinite loop exercises the watchdog;
        # this is not an amplifier result and never uses the application image directory.
        engine.SIM_ROOT.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=engine.SIM_ROOT) as tmp:
            directory = Path(tmp)
            loop = dict(image_bytes=b'0000006f\n')  # jal x0,0
            with patch.object(engine, "compile_for_params", return_value=loop), patch.object(engine,"WORK",directory), \
                    ThreadingHTTPServer(("127.0.0.1",0),Handler) as server:
                worker = threading.Thread(target=server.serve_forever)
                worker.start()
                try:
                    with self.assertRaises(RuntimeError) as caught:
                        post(f"http://127.0.0.1:{server.server_port}", dict(mode="xsim", params=BASE))
                    self.assertIsInstance(caught.exception.__cause__, HTTPError)
                    self.assertEqual(caught.exception.__cause__.code, 500)
                    error = json.loads(str(caught.exception))
                    self.assertEqual(set(error), {"error"})
                    self.assertIn("50000 cycles",error["error"])
                    self.assertFalse((directory/"spice_output.txt").exists())
                finally:
                    server.shutdown()
                    worker.join()

if __name__ == "__main__":
    unittest.main(verbosity=2)
