import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import versioning
import update_version_feed as feeds
import publish_release


class VersionTests(unittest.TestCase):
    def test_channels_and_preview_sequence(self):
        with patch.object(versioning, 'read_release_version', return_value='26.0.0'):
            self.assertEqual(versioning.resolve('dev', None, None, 1700000000, 'Preview 26.0.0-dev.96')['version'], '26.0.0-dev.97')
            self.assertEqual(versioning.resolve('dev', None, None, 1700000000, 'Preview 25.9.0-dev.96')['version'], '26.0.0-dev.1')
            self.assertEqual(versioning.resolve('contrib', None, '13', 1700000000, None)['version'], '26.0.0-contrib.13')
        for tag, channel in [('v26.0.0','stable'), ('v26.0.1-beta.2','beta'), ('v26.0.1-rc.3','rc')]:
            self.assertEqual(versioning.resolve('stable',tag,None,1700000000,None)['channel'], channel)
        for build in [0,-1,2147483648]:
            with self.assertRaises(SystemExit):
                versioning.resolve('stable','v26.0.0',None,build,None)

    def test_prepare_requires_resolve_and_patches_consistent_identity(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root/'app/ios/Runner').mkdir(parents=True)
            pubspec = root/'app/pubspec.yaml'
            pubspec.write_text('name: test\nversion: 26.0.0+1\n')
            (root/'app/ios/Runner/Info.plist').write_text('<plist><dict><key>CFBundleShortVersionString</key><string>$(FLUTTER_BUILD_NAME)</string><key>CFBundleVersion</key><string>$(FLUTTER_BUILD_NUMBER)</string></dict></plist>')
            command = [sys.executable,str(TOOLS/'versioning.py'),'prepare','--channel','dev','--version','26.0.0-dev.97']
            failed = subprocess.run(command,cwd=root,capture_output=True)
            self.assertNotEqual(failed.returncode,0)
            command += ['--build-id','1700000000','--commit-sha','abc1234']
            subprocess.run(command,cwd=root,check=True,capture_output=True)
            identity=json.loads((root/'app/build_identity.json').read_text())
            self.assertEqual(identity['APP_VERSION'],'26.0.0-dev.97')
            self.assertEqual(identity['APP_BUILD'],'1700000000')
            self.assertIn('26.0.0-dev.97+1700000000',pubspec.read_text())
            self.assertIn('<string>26.0.0</string>',(root/'app/ios/Runner/Info.plist').read_text())


class FeedTests(unittest.TestCase):
    def manifest(self,channel='dev',build=100):
        version={'stable':'26.0.0','beta':'26.0.1-beta.1','rc':'26.0.1-rc.1','dev':'26.0.1-dev.1'}[channel]
        return dict(version=version,channel=channel,build_id=str(build),commit_sha='a'*40,
                    assets=[dict(name='poisk-mirea-preview'+ext,size=10,sha256='b'*64) for ext in ['.apk','.ipa']])

    def test_channel_isolation_preserves_pages_and_stable_bytes(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            (root/'privacy.html').write_text('keep me')
            feeds.generate(self.manifest('stable',100),'owner/repo',root)
            stable=(root/'version.json').read_bytes()
            feeds.generate(self.manifest('beta',101),'owner/repo',root)
            beta=(root/'beta.json').read_bytes()
            feeds.generate(self.manifest('dev',102),'owner/repo',root)
            self.assertEqual(stable,(root/'version.json').read_bytes())
            self.assertEqual(beta,(root/'beta.json').read_bytes())
            self.assertEqual('keep me',(root/'privacy.html').read_text())
            self.assertEqual((root/'apps.json').read_bytes(),(root/'apps-beta.json').read_bytes())
            ios=json.loads((root/'apps.json').read_text(encoding='utf-8'))['apps']
            android=json.loads((root/'apps-android.json').read_text(encoding='utf-8'))['apps']
            self.assertEqual([e['channel'] for e in ios],['stable','beta','dev'])
            self.assertEqual([e['channel'] for e in android],['stable','beta','preview'])
            self.assertIn('/download/preview/',android[-1]['downloadURL'])
            self.assertEqual(android[-1]['build'],102)

    def test_no_partial_or_contributor_publication_or_rollback(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            feeds.generate(self.manifest('dev',200),'owner/repo',root)
            with self.assertRaises(ValueError):
                feeds.generate(self.manifest('dev',100),'owner/repo',root)
            partial=self.manifest();partial['assets'].pop()
            with self.assertRaises(ValueError):
                feeds.generate(partial,'owner/repo',root)
            contrib=self.manifest();contrib['channel']='contrib'
            with self.assertRaises(ValueError):
                feeds.generate(contrib,'owner/repo',root)

    def test_release_already_exists_is_not_overwritten(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            for ext in ['apk','ipa']:(root/('app.'+ext)).write_bytes(b'test')
            command=['publish_release.py','--repo','owner/repo','--channel','stable','--version','26.0.0',
                     '--build-number','100','--commit-sha','a'*40,'--apk',str(root/'app.apk'),'--ipa',str(root/'app.ipa')]
            old=os.getcwd()
            try:
                os.chdir(root)
                with patch.object(sys,'argv',command), patch.object(subprocess,'run',return_value=subprocess.CompletedProcess([],0,'{}','')) as run:
                    with self.assertRaises(SystemExit):publish_release.main()
                    self.assertEqual(run.call_count,1)
            finally:os.chdir(old)


if __name__ == '__main__':
    unittest.main()
