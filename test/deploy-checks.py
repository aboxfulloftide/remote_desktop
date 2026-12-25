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

    def test_lab_packages_require_explicit_selection(self):
        pins = module.versions(module.LOCK_LAB)
        self.assertEqual(set(pins) - set(module.versions()), {'gnome-shell', 'gnome-shell-common'})

        def fake(*cmd):
            ver = pins[cmd[-1]] + module.LOCK_LAB
            return ver + ' installed' if cmd[0] == 'dpkg-query' else 'Candidate: ' + ver

        with patch.object(module, 'out', fake), contextlib.redirect_stdout(io.StringIO()):
            module.audit(module.LOCK_LAB)
            with self.assertRaises(SystemExit):
                module.audit()

    def test_mixed_shell_rejected(self):
        pins = module.versions(module.LOCK_LAB)

        def fake(*cmd):
            pkg = cmd[-1]
            ver = pins[pkg] + ('' if pkg == 'gnome-shell-common' else module.LOCK_LAB)
            return ver + ' installed' if cmd[0] == 'dpkg-query' else 'Candidate: ' + ver

        with patch.object(module, 'out', fake), contextlib.redirect_stdout(io.StringIO()), \
                self.assertRaisesRegex(SystemExit, 'Mixed packages'):
            module.audit(module.LOCK_LAB)

    def test_lab_install_refuses_physical_machine(self):
        with patch.object(module.sp, 'run', return_value=module.sp.CompletedProcess([], 1)), \
                patch.object(module, 'prepare') as prepare, \
                self.assertRaisesRegex(SystemExit, 'test VM or --allow-physical-trial'):
            module.install(file.parent, 'gateway', suffix=module.LOCK_LAB)
        prepare.assert_not_called()

    def test_physical_trial_requires_explicit_lock_variant(self):
        with self.assertRaisesRegex(SystemExit, 'only to the lock experiment'):
            module.install(file.parent, 'gateway', allow_physical_trial=True)

    def test_physical_trial_opt_in_reaches_package_audit(self):
        with patch.object(module.sp, 'run', return_value=module.sp.CompletedProcess([], 1)), \
                patch.object(module, 'audit', side_effect=SystemExit('audit reached')) as audit, \
                self.assertRaisesRegex(SystemExit, 'audit reached'):
            module.install(file.parent, 'gateway', suffix=module.LOCK_LAB,
                           allow_physical_trial=True)
        audit.assert_called_once_with(module.LOCK_LAB)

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
