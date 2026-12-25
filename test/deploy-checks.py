"""Offline, unprivileged checks for the deployment guardrails."""
import contextlib
import importlib.machinery
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

file = Path(__file__).resolve().parents[1] / 'deploy-resolute'
loader = importlib.machinery.SourceFileLoader('deployment', str(file))
module = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(module)


class DeploymentTests(unittest.TestCase):
    def audit(self, changed=None, mixed=False):
        pins = module.versions()

        def fake(*cmd):
            name = cmd[-1]
            ver = pins[name]
            if mixed and name == 'gdm3':
                ver += '+rdphandoff1'
            if cmd[0] == 'dpkg-query':
                return ver + ' installed'
            return 'Candidate: ' + (ver + '.1' if name == changed else ver)

        with patch.object(module, 'out', fake), contextlib.redirect_stdout(io.StringIO()):
            module.audit()

    def test_stock(self):
        self.audit()

    def test_changed_candidate(self):
        with self.assertRaises(SystemExit):
            self.audit(changed='gdm3')

    def test_mixed(self):
        with self.assertRaises(SystemExit):
            self.audit(mixed=True)

    def test_unexpected_transaction(self):
        for line in ('Remv other', 'Inst other (1.0)'):
            with self.subTest(line=line), patch.object(module, 'out', return_value='Inst gdm3 (1.0)\n' + line), \
                    patch.object(module, 'run') as run, self.assertRaises(SystemExit):
                module.transaction(file.parent, ['gdm3'], apply=True)
            run.assert_not_called()

    def test_cache_is_revalidated_without_download(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / 'gdm3-src'
            src.mkdir()
            candidate = src / 'gdm3_test.deb'
            candidate.write_bytes(b'patched')
            (root / 'SHA256SUMS').write_text(f'{module.digest(candidate)}  gdm3-src/{candidate.name}\n')
            (root / 'original.deb').write_bytes(b'wrong stock package')

            def fake(*cmd):
                if cmd[0] == 'apt-cache':
                    return 'Filename: pool/original.deb\nSHA256: ' + '0' * 64
                return {'Package': 'gdm3', 'Version': '1+rdphandoff1',
                        'Architecture': 'amd64'}[cmd[-1]]

            with patch.object(module, 'out', fake), patch.object(module, 'run') as run, \
                    self.assertRaisesRegex(SystemExit, 'Checksum mismatch'):
                module.prepare(root, {'gdm3': '1'}, root, root)
            run.assert_not_called()

    def test_preflight_rejects_root(self):
        with patch.object(module.os, 'geteuid', return_value=0), \
                self.assertRaisesRegex(SystemExit, 'without sudo'):
            module.preflight(file.parent, file.parent)

    def test_corrupt_archive(self):
        with self.assertRaisesRegex(SystemExit, 'Checksum mismatch'):
            module.validate(file, 'gdm3', '1', '0' * 64)


if __name__ == '__main__':
    unittest.main()
