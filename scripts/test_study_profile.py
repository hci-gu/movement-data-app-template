import contextlib
from importlib.util import module_from_spec, spec_from_file_location
from io import StringIO
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


spec = spec_from_file_location("study_profile", Path(__file__).with_name("study-profile.py"))
profile = module_from_spec(spec)
spec.loader.exec_module(profile)


class StudyProfileTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        profiles = self.root / "deploy/profiles"
        profiles.mkdir(parents=True)
        for name in profile.PROFILES:
            (profiles / f"{name}.env.example").write_text("API_BASE_URL=\n", encoding="utf-8")
        self.enterContext(patch.object(profile, "ROOT", self.root))

    def invoke(self, *args):
        with patch("sys.argv", ["study-profile", *args]):
            return profile.main()

    def test_init_preserves_existing_profiles(self):
        filled = self.root / ".env.test"
        filled.write_text("already configured")
        self.invoke("init")
        self.assertEqual(filled.read_text(), "already configured")
        self.assertTrue(all((self.root / f".env.{name}").exists() for name in profile.PROFILES))

    def test_flutter_receives_only_the_public_url(self):
        (self.root / ".env.prod").write_text("KONTOAPI_CLIENT_SECRET=fixture\nAPI_BASE_URL=https://study.example\n")
        with patch.object(profile.shutil, "which", return_value="flutter"), patch.object(profile.subprocess, "call") as call:
            self.invoke("app", "prod")
        call.assert_called_once_with(["flutter", "run", "--dart-define=API_BASE_URL=https://study.example"], cwd=self.root)

    def test_deployment_origin_requires_https(self):
        (self.root / ".env.test").write_text("API_BASE_URL=http://study.example\n")
        with contextlib.redirect_stderr(StringIO()), self.assertRaises(SystemExit):
            self.invoke("app", "test")
