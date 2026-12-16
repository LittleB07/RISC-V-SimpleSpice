"""Plan B integration checks. Requires RISC-V GCC, no Vivado or board."""
import hashlib
from http.server import ThreadingHTTPServer
from pathlib import Path
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.request import urlopen

from regression import BASE

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'webapp'))
import compiler
from engine import pack_inputs
from server import Handler


class CompilerTest(unittest.TestCase):
    def test_static_inputs_and_artifacts(self):
        with tempfile.TemporaryDirectory(prefix='Plan B ') as temp, \
                patch.object(compiler, 'LATEST_DIR', Path(temp)), \
                patch.object(compiler, '_previous_state', {}):
            latest = Path(temp)
            source = (compiler.SW_DIR / 'simple_spice.c').read_bytes()
            for i, delta in enumerate(({}, {'Rb1': 51000}, {'topology': 1, 'Rs': 50},
                                       {'topology': 2, 'Rc': 0})):
                result = compiler.compile_for_params(*pack_inputs(dict(BASE, **delta)))
                self.assertEqual(result['c_params'].count('#define PARAM_'), 13)
                self.assertEqual(result['c_source'].splitlines(), source.decode().splitlines())
                self.assertEqual(result['rodata_bytes'], 0)
                self.assertEqual(result['audit']['total_whitelist'], 49)
                self.assertTrue(all(result['audit']['fp_counts'].values()))
                self.assertEqual([x['hex'] for x in result['instructions']], result['hex_lines'])
                self.assertEqual(sum(x['is_fp'] for x in result['instructions']), result['audit']['fp_total'])
                if i == 1:
                    changed = [result['c_params'].splitlines()[j] for j in result['changed_param_lines']]
                    self.assertTrue(any('PARAM_Rb1' in line for line in changed))
                    self.assertTrue(result['changed_indices'])
            files = dict(params='params_gen.h', asm='simple_spice.s', dis='simple_spice.dis',
                         hex='simple_spice_riscvtest.txt', bin='simple_spice.bin')
            self.assertEqual({p.name for p in latest.iterdir()}, set(files.values()) | {'simple_spice.elf'})
            self.assertEqual(hashlib.sha256((latest / files['bin']).read_bytes()).hexdigest(), result['sha256'])
            with ThreadingHTTPServer(('127.0.0.1', 0), Handler) as http:
                worker = threading.Thread(target=http.serve_forever)
                worker.start()
                try:
                    for kind, filename in dict(files, c='simple_spice.c').items():
                        url = f'http://127.0.0.1:{http.server_port}/api/artifact/latest/{kind}'
                        self.assertTrue(url.endswith(result['links'][kind]))
                        with urlopen(url + '?download=1', timeout=5) as response:
                            self.assertEqual(response.headers.get_filename(), filename)
                            self.assertEqual(response.read(), source if kind == 'c' else (latest / filename).read_bytes())
                finally:
                    http.shutdown()
                    worker.join()


if __name__ == '__main__':
    unittest.main()
