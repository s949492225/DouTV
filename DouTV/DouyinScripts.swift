import Foundation

enum DouyinScripts {
    static let prelude = #"""
    const parse = text => { try { return JSON.parse(text); } catch (e) { return null; } };
    const first = value => (value && value.url_list && value.url_list[0]) || null;
    const imageURL = value => {
      if (!value) return null;
      if (typeof value === 'string') return value;
      if (Array.isArray(value)) {
        for (const item of value) {
          const candidate = imageURL(item);
          if (candidate) return candidate;
        }
        return null;
      }
      return first(value) || (typeof value.url === 'string' ? value.url : null);
    };
    const base = {
      device_platform: 'webapp', aid: '6383', channel: 'channel_pc_web', pc_client_type: '1',
      version_code: '190500', version_name: '19.5.0', cookie_enabled: 'true',
      screen_width: '1536', screen_height: '864', browser_language: 'zh-CN',
      browser_platform: 'Win32', browser_name: 'Chrome', browser_version: '131.0.0.0',
      browser_online: 'true', engine_name: 'Blink', engine_version: '131.0.0.0',
      os_name: 'Windows', os_version: '10', cpu_core_num: '16', device_memory: '8',
      platform: 'PC', downlink: '10', effective_type: '4g', round_trip_time: '50'
    };
    const q = extra => new URLSearchParams(Object.assign({}, base, extra || {})).toString();
    const pickPlay = list => (list || []).find(url => !url.includes('/aweme/v1/play/')) || (list && list[0]) || null;
    const pickRedirect = list => (list || []).find(url => url.includes('/aweme/v1/play/')) || null;
    const resolution = rate => {
      const address = rate.play_addr || {};
      if (address.width && address.height) return Math.min(address.width, address.height);
      const match = /(?:^|_)(\d{3,4})_/.exec(rate.gear_name || '');
      return match ? Number(match[1]) : 0;
    };
    const decodable = rate => !/_2$/.test(rate.gear_name || '');
    const withAudio = rate => (!rate.format || rate.format === 'mp4') && decodable(rate);
    const usableRates = video => (video.bit_rate || []).filter(rate =>
      rate && withAudio(rate) && rate.play_addr && rate.play_addr.url_list && rate.play_addr.url_list.length
      && !/adapt_lowest|lower/i.test(rate.gear_name || '')
    );
    const bestRate = video => {
      const rates = usableRates(video);
      rates.sort((a, b) => ((b.bit_rate || 0) * (b.is_h265 ? 1.4 : 1))
        - ((a.bit_rate || 0) * (a.is_h265 ? 1.4 : 1)));
      return rates[0] || null;
    };
    const gearList = video => {
      const best = {};
      for (const rate of usableRates(video)) {
        const size = resolution(rate);
        if (!size) continue;
        const score = (rate.bit_rate || 0) * (rate.is_h265 ? 1.4 : 1);
        const address = rate.play_addr.url_list;
        if (!best[size] || score > best[size].score) {
          best[size] = { score, url: pickRedirect(address) || pickPlay(address) };
        }
      }
      return Object.keys(best)
        .map(size => ({ res: Number(size), url: best[size].url }))
        .filter(item => item.url)
        .sort((a, b) => b.res - a.res);
    };
    const mapAweme = aweme => {
      const video = aweme.video || {};
      const addresses = (video.play_addr && video.play_addr.url_list) || [];
      const best = bestRate(video);
      const allAddresses = addresses.concat(
        (video.bit_rate || []).filter(withAudio).flatMap(rate =>
          (rate.play_addr && rate.play_addr.url_list) || []
        )
      );
      const redirect = pickRedirect(best ? best.play_addr.url_list : addresses) || pickRedirect(allAddresses);
      const stats = aweme.statistics || {};
      const author = aweme.author || {};
      const music = aweme.music || {};
      return {
        id: String(aweme.aweme_id),
        desc: aweme.desc || '',
        width: video.width || 0,
        height: video.height || 0,
        duration: (video.duration || 0) / 1000,
        play: redirect || pickPlay(best ? best.play_addr.url_list : addresses) || pickPlay(addresses),
        cover: first(video.origin_cover) || first(video.cover) || null,
        author: {
          name: author.nickname || '',
          avatar: first(author.avatar_thumb),
          secUid: author.sec_uid || null,
          uid: author.uid ? String(author.uid) : null,
          signature: author.signature || '',
          cover: imageURL(author.cover_url) || imageURL(author.white_cover_url),
          followers: author.follower_count || author.mplatform_followers_count || 0,
          following: author.following_count || 0,
          likes: author.total_favorited || 0,
          works: author.aweme_count || 0,
          ip: author.ip_location || null
        },
        stats: {
          digg: stats.digg_count || 0,
          comment: stats.comment_count || 0,
          collect: stats.collect_count || 0,
          share: stats.share_count || 0
        },
        music: music.title || '',
        isAd: (aweme.is_ads || aweme.raw_ad_data) ? true : null,
        publishedAt: typeof aweme.create_time === 'number' ? aweme.create_time : null,
        userDigged: aweme.user_digged ? 1 : 0,
        isCollect: (aweme.is_collect || aweme.is_collected || aweme.collect_stat === 1) ? 1 : 0
      };
    };
    """#

    static let feed = #"""
    const params = Object.assign({}, base, {
      count: '12',
      refresh_index: refresh,
      video_type_select: '1',
      aweme_pc_rec_raw_data: JSON.stringify({
        is_client: false,
        ff_danmaku_status: 0,
        danmaku_switch_status: 0
      }),
      globalwid: '',
      pull_type: pull,
      min_window: '0',
      free_right: '0',
      ug_source: '',
      creative_id: ''
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/tab/feed/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s,
        items: [],
        hasMore: false,
        msg: '抖音返回了空页面，请稍后重试'
      });
    }
    const items = (decoded.aweme_list || [])
      .filter(aweme => aweme && aweme.video && !aweme.cell_room)
      .map(mapAweme)
      .filter(aweme => aweme.play);
    return JSON.stringify({
      status: response.s,
      items,
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let comments = #"""
    const params = Object.assign({}, base, {
      aweme_id: id,
      cursor: cursor,
      count: '20',
      item_type: '0',
      insert_ids: '',
      whale_cut_token: '',
      cut_version: '1',
      rcFT: ''
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/comment/list/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s,
        items: [],
        cursor: 0,
        hasMore: false,
        total: 0,
        msg: '评论加载失败'
      });
    }
    const items = (decoded.comments || []).map(comment => {
      const user = comment.user || {};
      return {
        id: String(comment.cid || comment.comment_id || ''),
        text: comment.text || '',
        name: user.nickname || '抖音用户',
        avatar: first(user.avatar_thumb),
        digg: comment.digg_count || 0,
        time: comment.create_time || 0,
        replies: comment.reply_comment_total || 0,
        ip: comment.ip_label || null,
        replyToName: comment.reply_to_username || null
      };
    });
    return JSON.stringify({
      status: response.s,
      items,
      cursor: decoded.cursor || 0,
      hasMore: !!decoded.has_more,
      total: decoded.total || items.length,
      msg: decoded.status_msg || null
    });
    """#

    static let search = #"""
    const [offsetValue, searchID] = String(cursor || '0').split('|');
    const params = Object.assign({}, base, {
      search_channel: 'aweme_general',
      keyword: keyword,
      search_source: 'normal_search',
      query_correct_type: '1',
      is_filter_search: '0',
      from_group_id: '',
      offset: offsetValue,
      count: offsetValue === '0' ? '20' : '10',
      need_filter_settings: offsetValue === '0' ? '1' : '0',
      list_type: 'single'
    }, searchID ? { search_id: searchID } : {});
    const response = await req(
      'GET',
      '/aweme/v1/web/general/search/single/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s,
        code: null,
        items: [],
        cursor: '0',
        hasMore: false,
        msg: '搜索服务没有返回数据'
      });
    }
    const entries = Array.isArray(decoded.data) ? decoded.data : [];
    const items = entries
      .filter(entry => entry && entry.type === 1 && entry.aweme_info)
      .map(entry => mapAweme(entry.aweme_info))
      .filter(item => item.play);
    const nextSearchID = searchID
      || (decoded.log_pb && decoded.log_pb.impr_id)
      || (decoded.extra && decoded.extra.logid)
      || '';
    return JSON.stringify({
      status: response.s,
      code: decoded.status_code ?? null,
      items,
      cursor: String(decoded.cursor ?? 0) + '|' + nextSearchID,
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null,
      verify: !!(
        decoded.search_nil_info
        && decoded.search_nil_info.search_nil_type === 'verify_check'
      )
    });
    """#

    static let following = #"""
    const params = Object.assign({}, base, {
      cursor: cursor,
      level: '1',
      count: '20',
      pull_type: cursor === '0' ? '0' : '2'
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/follow/feed/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s,
        items: [],
        cursor: '0',
        hasMore: false,
        msg: '关注流没有返回数据'
      });
    }
    const items = (decoded.data || [])
      .map(entry => entry && (entry.aweme || entry.aweme_info))
      .filter(Boolean)
      .map(mapAweme)
      .filter(item => item.play);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.cursor ?? 0),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let authorProfile = #"""
    const params = Object.assign({}, base, {
      sec_user_id: secUid,
      publish_video_strategy_type: '2',
      personal_center_strategy: '1'
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/user/profile/other/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s,
        user: null,
        msg: '作者资料加载失败'
      });
    }
    const user = decoded.user || null;
    const cover = user
      ? imageURL(user.cover_url) || imageURL(user.white_cover_url)
      : null;
    return JSON.stringify({
      status: response.s,
      user: user ? {
        name: user.nickname || '',
        avatar: imageURL(user.avatar_larger) || imageURL(user.avatar_thumb),
        signature: user.signature || '',
        secUid: user.sec_uid || '',
        uid: user.uid ? String(user.uid) : '',
        followers: user.follower_count || user.mplatform_followers_count || 0,
        following: user.following_count || 0,
        likes: user.total_favorited || 0,
        works: user.aweme_count || 0,
        ip: user.ip_location || null,
        cover: cover,
        followStatus: typeof user.follow_status === 'number' ? user.follow_status : 0,
        blocked: !!user.is_block
      } : null,
      msg: decoded.status_msg || null
    });
    """#

    static let authorPosts = #"""
    const params = {
      device_platform: 'webapp',
      aid: '6383',
      channel: 'channel_pc_web',
      sec_user_id: secUid,
      max_cursor: cursor,
      locate_query: 'false',
      show_live_replay_strategy: '1',
      need_time_list: cursor === '0' ? '1' : '0',
      time_list_query: '0',
      whale_cut_token: '',
      cut_version: '1',
      count: '18',
      publish_video_strategy_type: '2',
      from_user_page: '1',
      update_version_code: '170400',
      pc_client_type: '1',
      pc_libra_divert: 'Windows',
      support_h265: '1',
      support_dash: '1',
      cpu_core_num: '16',
      version_code: '290100',
      version_name: '29.1.0',
      cookie_enabled: 'true',
      screen_width: '1536',
      screen_height: '864',
      browser_language: 'zh-CN',
      browser_platform: 'Win32',
      browser_name: 'Chrome',
      browser_version: '131.0.0.0',
      browser_online: 'true',
      engine_name: 'Blink',
      engine_version: '131.0.0.0',
      os_name: 'Windows',
      os_version: '10',
      device_memory: '8',
      platform: 'PC',
      downlink: '10',
      effective_type: '4g',
      round_trip_time: '50'
    };
    const response = await req(
      'GET',
      '/aweme/v1/web/aweme/post/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '作者作品加载失败'
      });
    }
    const items = (decoded.aweme_list || [])
      .filter(aweme => aweme && aweme.video && !aweme.is_ads)
      .map(mapAweme)
      .filter(item => item.play);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.max_cursor ?? cursor),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let live = #"""
    const params = {
      aid: '6383',
      app_name: 'douyin_web',
      live_id: '1',
      device_platform: 'web',
      language: 'zh-CN',
      enter_from: 'link_share',
      cookie_enabled: 'true',
      screen_width: '1536',
      screen_height: '864',
      browser_language: 'zh-CN',
      browser_platform: 'Win32',
      browser_name: 'Chrome',
      browser_version: '131.0.0.0',
      os_name: 'Windows',
      os_version: '10',
      channel: 'channel_pc_web',
      request_tag_from: 'web',
      need_map: '1',
      liveid: '1',
      is_draw: '1',
      inner_from_drawer: '0',
      custom_count: '20',
      action: 'load_more',
      action_type: 'loadmore',
      enter_source: 'web_homepage_hot_web_live_card',
      source_key: 'web_homepage_hot_web_live_card',
      is_ssr: 'true',
      maxtime: maxtime
    };
    const response = await req(
      'GET',
      'https://live.douyin.com/webcast/feed/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded || !Array.isArray(decoded.data)) {
      return JSON.stringify({
        status: response.s === 200 ? 403 : response.s,
        items: [],
        message: '直播列表加载失败'
      });
    }
    const items = decoded.data
      .filter(entry => entry && entry.type === 1 && entry.data && entry.data.stream_url)
      .map(entry => {
        const room = entry.data;
        const stream = room.stream_url || {};
        const owner = room.owner || {};
        return {
          id: String(room.id_str || room.id),
          webRID: String(entry.web_rid || owner.web_rid || ''),
          title: room.title || '',
          owner: owner.nickname || '',
          avatar: first(owner.avatar_thumb),
          cover: first(room.cover),
          viewers: (room.stats && room.stats.user_count_str) || room.user_count_str || '',
          hls: stream.hls_pull_url_map || (stream.hls_pull_url
            ? { [stream.default_resolution || 'HD1']: stream.hls_pull_url }
            : {})
        };
      })
      .filter(room => room.id && Object.keys(room.hls).length > 0);
    return JSON.stringify({ status: response.s, items, message: decoded.status_msg || null });
    """#
}
