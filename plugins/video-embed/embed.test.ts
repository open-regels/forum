// @vitest-environment jsdom
import { beforeEach, describe, expect, it } from 'vitest';

import { embedVideos } from './embed';

const BASE = 'https://media.example/alef-videos';
let root: HTMLElement;

const show = (html: string, base = BASE) => {
  root.innerHTML = html;
  embedVideos(root, base);
  return root;
};

beforeEach(() => {
  root = document.createElement('article');
});

describe('a paragraph with only a link to a video of ours', () => {
  it('becomes a player with Dutch subtitles', () => {
    show(`<p><a href="${BASE}/Aggregatie_ALEF350.mp4">Video: aggregatie</a></p>`);

    const video = root.querySelector('figure.or-video > video') as HTMLVideoElement;
    expect(root.querySelector('p')).toBeNull();
    expect(video.getAttribute('src')).toBe(`${BASE}/Aggregatie_ALEF350.mp4`);
    expect(video.hasAttribute('controls')).toBe(true);
    expect(video.hasAttribute('autoplay')).toBe(false);
    expect(video.hasAttribute('playsinline')).toBe(true);
    expect(video.getAttribute('preload')).toBe('metadata');
    expect(video.getAttribute('crossorigin')).toBe('anonymous');

    const track = video.querySelector('track') as HTMLTrackElement;
    expect(track.getAttribute('src')).toBe(`${BASE}/Aggregatie_ALEF350.vtt`);
    expect(track.getAttribute('kind')).toBe('subtitles');
    expect(track.getAttribute('srclang')).toBe('nl');
    expect(track.getAttribute('label')).toBe('Nederlands');
    expect(track.hasAttribute('default')).toBe(true);
  });

  it('gives the player the text of the link as its name', () => {
    show(`<p><a href="${BASE}/a.mp4">Video: "één" &lt;b&gt;</a></p>`);
    expect(root.querySelector('figure')?.getAttribute('aria-label')).toBe('Video: "één" <b>');
  });

  it('may have white space around the link', () => {
    show(`<p>\n <a href="${BASE}/a.mp4">Video</a> </p>`);
    expect(root.querySelectorAll('video')).toHaveLength(1);
  });

  it('is found more than once, and a second run changes nothing', () => {
    show(`<p><a href="${BASE}/a.mp4">A</a></p><ul><li><p><a href="${BASE}/b.mp4">B</a></p></li></ul>`);
    const first = root.innerHTML;
    embedVideos(root, BASE);
    expect(root.querySelectorAll('video')).toHaveLength(2);
    expect(root.innerHTML).toBe(first);
  });
});

describe('everything else stays as it is', () => {
  it.each([
    ['text next to the link', `<p>Zie <a href="${BASE}/a.mp4">Video</a></p>`],
    ['the line with downloads', `<p><a href="${BASE}/a.mp4">Download</a> · <a href="${BASE}/a.vtt">Ondertitels</a></p>`],
    ['two links', `<p><a href="${BASE}/a.mp4">A</a><a href="${BASE}/b.mp4">B</a></p>`],
    ['an image as link', `<p><a href="${BASE}/a.mp4"><img src="/a.png" alt="A"></a></p>`],
    ['a link outside a paragraph', `<ul><li><a href="${BASE}/a.mp4">A</a></li></ul>`],
    ['subtitles', `<p><a href="${BASE}/a.vtt">A</a></p>`],
    ['another host', '<p><a href="https://evil.example/alef-videos/a.mp4">A</a></p>'],
    ['a host that starts like ours', '<p><a href="https://media.example.evil.example/alef-videos/a.mp4">A</a></p>'],
    ['another container', '<p><a href="https://media.example/alef-videos-2/a.mp4">A</a></p>'],
    ['a folder', `<p><a href="${BASE}/x/a.mp4">A</a></p>`],
    ['a way out of the container', `<p><a href="${BASE}/../a.mp4">A</a></p>`],
    ['a query', `<p><a href="${BASE}/a.mp4?x=1">A</a></p>`],
    ['http instead of https', '<p><a href="http://media.example/alef-videos/a.mp4">A</a></p>'],
    ['a script', '<p><a href="javascript:alert(1)//a.mp4">A</a></p>'],
    ['no address', '<p><a>A</a></p>'],
  ])('%s', (_, html) => {
    show(html);
    const after = root.innerHTML;
    root.innerHTML = html;
    expect(after).toBe(root.innerHTML);
  });

  it('without a base address', () => {
    show('<p><a href="/a.mp4">A</a></p>', '');
    expect(root.querySelector('video')).toBeNull();
  });
});
