package videoembed

import "testing"

func TestConfigReceiver(t *testing.T) {
	for config, want := range map[string]string{
		`{"video_base":"https://a.blob.core.windows.net/alef-videos"}`:    "https://a.blob.core.windows.net/alef-videos",
		`{"video_base":" https://a.blob.core.windows.net/alef-videos/ "}`: "https://a.blob.core.windows.net/alef-videos",
		`{"video_base":"http://localhost:9099/alef-videos"}`:              "http://localhost:9099/alef-videos",
		`{"video_base":""}`: "",
		`{}`:                "",
	} {
		p := &Plugin{}
		if err := p.ConfigReceiver([]byte(config)); err != nil || p.videoBase() != want {
			t.Errorf("%s: got %q, %v; want %q", config, p.videoBase(), err, want)
		}
	}
}

func TestConfigReceiverKeepsTheOldValueOnAnError(t *testing.T) {
	p := &Plugin{}
	p.base.Store("https://a.example/videos")
	for _, config := range []string{
		`{"video_base":"http://a.example/videos"}`,
		`{"video_base":"https://a.example"}`,
		`{"video_base":"https://a.example/videos?x=1"}`,
		`{"video_base":"javascript:alert(1)"}`,
		`not json`,
	} {
		if err := p.ConfigReceiver([]byte(config)); err == nil || p.videoBase() != "https://a.example/videos" {
			t.Errorf("%s: accepted, or the old value is gone: %q", config, p.videoBase())
		}
	}
}
