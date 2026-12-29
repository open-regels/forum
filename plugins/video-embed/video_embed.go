// Package videoembed is the server side of the plugin that shows a link to one of our
// videos as a player. It holds one setting, the address of the container, and tells the
// browser what it is. The player itself is made in the browser, in embed.ts.
package videoembed

import (
	"encoding/json"
	"net/http"
	"regexp"
	"strings"
	"sync/atomic"

	"github.com/apache/answer/plugin"
	"github.com/gin-gonic/gin"
	"github.com/segmentfault/pacman/errors"
)

// http only for a test on the same machine.
var validBase = regexp.MustCompile(`^(https://[a-z0-9.-]+|http://localhost(:\d+)?)(/[A-Za-z0-9_-]+)+$`)

type settings struct {
	VideoBase string `json:"video_base"`
}

// Plugin is safe for concurrent use: an administrator can save while others read.
type Plugin struct {
	base atomic.Value
}

func init() {
	plugin.Register(&Plugin{})
}

func dutch(text string) plugin.Translator {
	return plugin.Translator{Fn: func(*plugin.GinContext) string { return text }}
}

func (p *Plugin) videoBase() string {
	base, _ := p.base.Load().(string)
	return base
}

func (p *Plugin) Info() plugin.Info {
	return plugin.Info{
		Name:        dutch("Video's"),
		SlugName:    "video_embed",
		Description: dutch("Toont een link naar een van onze eigen video's als speler met ondertitels."),
		Author:      "Open Regels",
		Version:     "1.0.0",
		Link:        "https://github.com/open-regels/forum/tree/main/plugins/video-embed",
	}
}

func (p *Plugin) ConfigFields() []plugin.ConfigField {
	return []plugin.ConfigField{{
		Name:  "video_base",
		Type:  plugin.ConfigTypeInput,
		Title: dutch("Adres van de video's"),
		Description: dutch("Alleen links onder dit adres worden een speler, bijvoorbeeld " +
			"https://<account>.blob.core.windows.net/alef-videos. Leeg: alle links blijven links."),
		UIOptions: plugin.ConfigFieldUIOptions{InputType: plugin.InputTypeUrl},
		Value:     p.videoBase(),
	}}
}

func (p *Plugin) ConfigReceiver(config []byte) error {
	var s settings
	if err := json.Unmarshal(config, &s); err != nil {
		return errors.BadRequest("base.request_format_error").WithError(err)
	}
	base := strings.TrimRight(strings.TrimSpace(s.VideoBase), "/")
	if base != "" && !validBase.MatchString(base) {
		return errors.BadRequest("error.common.invalid_url")
	}
	p.base.Store(base)
	return nil
}

func (p *Plugin) RegisterUnAuthRouter(r *gin.RouterGroup) {
	r.GET("/video-embed/config", func(ctx *gin.Context) {
		ctx.JSON(http.StatusOK, gin.H{
			"code": http.StatusOK, "reason": "base.success", "msg": "", "data": settings{p.videoBase()},
		})
	})
}

func (p *Plugin) RegisterAuthUserRouter(*gin.RouterGroup)  {}
func (p *Plugin) RegisterAuthAdminRouter(*gin.RouterGroup) {}
