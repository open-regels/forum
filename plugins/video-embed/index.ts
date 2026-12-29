import { RefObject, useEffect } from 'react';

import type Request from '@/utils/request';
import { PluginType } from '@/utils/pluginKit/interface';

import { embedVideos } from './embed';

let base: Promise<string> | undefined;

// Once per page load. After a failure the links stay, and the next page tries again.
const videoBase = (request: typeof Request) => {
  base ??= request
    .get<{ video_base: string }>('/answer/api/v1/video-embed/config')
    .then((config) => config.video_base)
    .catch(() => {
      base = undefined;
      return '';
    });
  return base;
};

const useVideoEmbed = (
  target: HTMLElement | RefObject<HTMLElement> | null,
  request?: typeof Request,
) => {
  const element = target instanceof HTMLElement ? target : target?.current;

  useEffect(() => {
    if (!element || !request) {
      return undefined;
    }
    // Answer writes the text again after an edit, and at every key in the preview.
    let observer: MutationObserver | undefined;
    let gone = false;
    videoBase(request).then((address) => {
      if (gone || !address) {
        return;
      }
      embedVideos(element, address);
      observer = new MutationObserver(() => embedVideos(element, address));
      observer.observe(element, { childList: true, subtree: true });
    });
    return () => {
      gone = true;
      observer?.disconnect();
    };
  }, [element]);
};

export default {
  info: { slug_name: 'video_embed', type: PluginType.Render },
  component: () => null,
  hooks: { useRender: [useVideoEmbed] },
};
