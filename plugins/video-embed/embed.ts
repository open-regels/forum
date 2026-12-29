// The address of the video if this paragraph holds nothing but a link to one.
const videoIn = (paragraph: Element, base: string): HTMLAnchorElement | null => {
  const content = Array.from(paragraph.childNodes).filter(
    (node) => node.nodeType !== Node.TEXT_NODE || node.textContent?.trim(),
  );
  const link = content[0];
  if (
    content.length !== 1 ||
    !(link instanceof HTMLAnchorElement) ||
    link.childElementCount > 0
  ) {
    return null;
  }
  // href is the address as the browser understands it, so ".." is already gone.
  const inside = link.href.startsWith(`${base}/`);
  return inside && /^[\w-]+\.mp4$/.test(link.href.slice(base.length + 1))
    ? link
    : null;
};

const player = (link: HTMLAnchorElement): HTMLElement => {
  const track = document.createElement('track');
  track.kind = 'subtitles';
  track.srclang = 'nl';
  track.label = 'Nederlands';
  track.src = link.href.replace(/\.mp4$/, '.vtt');
  track.default = true;

  const video = document.createElement('video');
  video.controls = true;
  video.preload = 'metadata';
  // Without this the browser refuses subtitles from another host.
  video.crossOrigin = 'anonymous';
  video.setAttribute('playsinline', '');
  video.append(track);
  video.src = link.href;

  const figure = document.createElement('figure');
  figure.className = 'or-video';
  figure.setAttribute('aria-label', link.textContent?.trim() || 'Video');
  figure.append(video);
  return figure;
};

/** Replace every paragraph that is only a link to one of our videos by a player. */
export const embedVideos = (root: Element, base: string) => {
  if (!base) {
    return;
  }
  root.querySelectorAll('p').forEach((paragraph) => {
    const link = videoIn(paragraph, base);
    if (link) {
      paragraph.replaceWith(player(link));
    }
  });
};
