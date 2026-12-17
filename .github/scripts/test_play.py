from unittest import TestCase
from unittest.mock import patch
import play

class PlayTest(TestCase):
    def setUp(self):
        patcher=patch("play.call")
        self.call=patcher.start()
        self.addCleanup(patcher.stop)
        self.prefix=[{"id":"test"}, {"tracks":[{"releases":[{"versionCodes":["18"]}]}]}, {"bundles":[{"versionCode":17}]}]

    def test_access_discards_edit(self):
        self.call.side_effect=self.prefix+[{}]
        play.run(["check"])
        self.call.assert_called_with("/test","DELETE")

    @patch.dict("os.environ", {"GITHUB_REF":"refs/heads/other"})
    def test_no_live_track(self):
        with self.assertRaises(ValueError):
            play.run(["production","foo.aab","19"])
        self.call.assert_not_called()

    def test_reject_duplicate(self):
        self.call.side_effect=self.prefix+[{}]
        with self.assertRaises(ValueError):
            play.run(["internal","foo.aab","18"])
        self.call.assert_called_with("/test","DELETE")

    @patch("play.Path.read_bytes",return_value=b"signed")
    def test_wrong_bundle(self,_):
        self.call.side_effect=self.prefix+[{"versionCode":20},{}]
        with self.assertRaises(ValueError):
            play.run(["internal","foo.aab","19"])
        self.call.assert_called_with("/test","DELETE")

    @patch("play.Path.read_bytes",return_value=b"signed")
    def test_internal(self,_):
        self.call.side_effect=self.prefix+[{"versionCode":19},{},{}]
        play.run(["internal","foo.aab","19"])
        put=self.call.call_args_list[-2].args
        self.assertEqual(put[0:2],("/test/tracks/internal","PUT"))
        self.assertEqual(put[2]["releases"][0]["versionCodes"],["19"])
        self.call.assert_called_with("/test:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW","POST",{})

    @patch("play.Path.read_bytes",return_value=b"signed")
    def test_denied_commit(self,_):
        self.call.side_effect=self.prefix+[{"versionCode":19},{},PermissionError(),{}]
        with self.assertRaises(PermissionError):
            play.run(["internal","foo.aab","19"])
        self.call.assert_called_with("/test","DELETE")

    @patch.dict("os.environ",{"GITHUB_REF":"refs/heads/main"})
    @patch("play.Path.read_bytes",return_value=b"signed")
    def test_validate(self,_):
        self.call.side_effect=self.prefix+[{"versionCode":19},{},{},{}]
        play.run(["validate","foo.aab","19"])
        self.assertEqual(self.call.call_args_list[-2].args[0],"/test:validate")
        self.call.assert_called_with("/test","DELETE")

    @patch.dict("os.environ",{"GITHUB_REF":"refs/heads/main"})
    @patch("play.Path.read_bytes",return_value=b"signed")
    def test_prod(self,_):
        self.call.side_effect=self.prefix+[{"versionCode":19},{},{},{}]
        play.run(["production","foo.aab","19"])
        self.assertEqual(self.call.call_args_list[-3].args[0],"/test/tracks/production")
        self.assertEqual(self.call.call_args_list[-2].args[0],"/test:validate")
        self.call.assert_called_with("/test:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW","POST",{})
