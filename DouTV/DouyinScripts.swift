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
    const scalarText = value => {
      if (value === null || value === undefined) return null;
      const text = String(value).trim();
      return text && text !== '0' ? text : null;
    };
    const stableID = (value, stringValue) => {
      const explicit = typeof stringValue === 'string'
        ? stringValue.trim()
        : '';
      if (explicit && explicit !== '0') return explicit;
      if (typeof value === 'string') {
        const text = value.trim();
        return text && text !== '0' ? text : '';
      }
      if (typeof value === 'number' && Number.isSafeInteger(value) && value > 0) {
        return String(value);
      }
      return '';
    };
    const douyinID = user => user
      ? scalarText(user.unique_id) || scalarText(user.short_id) || scalarText(user.uid)
      : null;
    const base = {
      device_platform: 'webapp', aid: '6383', channel: 'channel_pc_web', pc_client_type: '1',
      pc_libra_divert: 'Mac', update_version_code: '170400', support_h265: '1',
      support_dash: '0', version_code: '170400', version_name: '17.4.0',
      cookie_enabled: 'true', screen_width: '1440', screen_height: '900',
      browser_language: 'zh-CN', browser_platform: 'MacIntel', browser_name: 'Safari',
      browser_version: '26.0', browser_online: 'true', engine_name: 'WebKit',
      engine_version: '605.1.15', os_name: 'Mac OS', os_version: '10.15.7',
      cpu_core_num: '8', device_memory: '8',
      platform: 'PC', downlink: '10', effective_type: '4g', round_trip_time: '50'
    };
    const q = extra => new URLSearchParams(Object.assign({}, base, extra || {})).toString();
    const readStatus = response =>
      response && typeof response.t === 'string' && response.t.trim()
        ? response.s
        : 403;
    const businessStatus = (decoded, response) => {
      const code = Number(decoded && decoded.status_code);
      if (!Number.isFinite(code) || code === 0) return readStatus(response);
      return code === 8 ? 401 : 403;
    };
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
        .map(size => ({ resolution: Number(size), url: best[size].url }))
        .filter(item => item.url)
        .sort((a, b) => b.resolution - a.resolution);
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
      const hashtags = [...new Set([
        ...(aweme.text_extra || []).map(item => item && item.hashtag_name),
        ...(aweme.cha_list || []).map(item => item && item.cha_name)
      ].filter(tag => typeof tag === 'string' && tag.trim()))];
      return {
        id: stableID(aweme.aweme_id, aweme.aweme_id_str),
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
          uid: stableID(author.uid, author.uid_str) || null,
          douyinID: douyinID(author),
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
        gears: gearList(video),
        hashtags: hashtags,
        images: (aweme.images || []).map(first).filter(Boolean),
        isAd: (aweme.is_ads || aweme.raw_ad_data || aweme.ad_info) ? true : null,
        publishedAt: typeof aweme.create_time === 'number' ? aweme.create_time : null,
        userDigged: aweme.user_digged ? 1 : 0,
        isCollect: (aweme.is_collect || aweme.is_collected || aweme.collect_stat === 1) ? 1 : 0
      };
    };
    const itemPlayable = item => !!(
      item && item.id && item.play && !(item.images && item.images.length)
    );
    """#

    static let feed = #"""
    const params = Object.assign({}, base, {
      count: '10',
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
        status: readStatus(response),
        items: [],
        hasMore: false,
        msg: '抖音返回了空页面，请稍后重试'
      });
    }
    const items = (decoded.aweme_list || [])
      .filter(aweme => aweme && aweme.video && !aweme.cell_room)
      .map(mapAweme)
      .filter(itemPlayable);
    return JSON.stringify({
      status: businessStatus(decoded, response),
      items,
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let playbackStats = #"""
    const response = await req(
      'POST',
      '/aweme/v2/web/aweme/stats/?' + q({}),
      new URLSearchParams({
        aweme_type: type,
        item_id: id,
        source: '0',
        play_delta: '1'
      }).toString()
    );
    return JSON.stringify({
      status: response.s,
      body: response.t || ''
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
        status: readStatus(response),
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
        replyToName: comment.reply_to_username || null,
        uid: user.uid ? String(user.uid) : null,
        isDigged: comment.user_digged || 0,
        images: (comment.image_list || [])
          .map(image =>
            first(image.medium_url)
            || first(image.thumb_url)
            || first(image.crop_url)
            || first(image.origin_url)
            || imageURL(image)
          )
          .filter(Boolean)
      };
    });
    return JSON.stringify({
      status: businessStatus(decoded, response),
      items,
      cursor: decoded.cursor || 0,
      hasMore: !!decoded.has_more,
      total: decoded.total || items.length,
      msg: decoded.status_msg || null
    });
    """#

    static let commentReplies = #"""
    const mapComment = comment => {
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
        replyToName: comment.reply_to_username || null,
        uid: user.uid ? String(user.uid) : null,
        isDigged: comment.user_digged || 0,
        images: (comment.image_list || [])
          .map(image =>
            first(image.medium_url)
            || first(image.thumb_url)
            || first(image.crop_url)
            || first(image.origin_url)
            || imageURL(image)
          )
          .filter(Boolean)
      };
    };
    const parseReplies = response => {
      const decoded = parse(response.t);
      if (!decoded || !Array.isArray(decoded.comments)) return null;
      return {
        status: response.s,
        items: decoded.comments.map(mapComment).filter(item => item.id),
        cursor: decoded.cursor || 0,
        hasMore: !!decoded.has_more,
        total: decoded.total || decoded.comments.length,
        msg: decoded.status_msg || null
      };
    };
    let response = await req(
      'GET',
      '/aweme/v2/web/comment/list/reply/?' + new URLSearchParams({
        item_id: id,
        comment_id: commentID,
        cut_version: '1',
        cursor: String(cursor || 0),
        count: '10',
        item_type: '0'
      }).toString()
    );
    let page = parseReplies(response);
    if (!page) {
      response = await req(
        'GET',
        '/aweme/v1/web/comment/list/reply/?' + new URLSearchParams({
          item_id: id,
          comment_id: commentID,
          cut_version: '1',
          cursor: String(cursor || 0),
          count: '10',
          item_type: '0'
        }).toString()
      );
      page = parseReplies(response);
    }
    return JSON.stringify(page || {
      status: readStatus(response),
      items: [],
      cursor: 0,
      hasMore: false,
      total: 0,
      msg: '抖音没有返回回复'
    });
    """#

    static let commentEmoji = #"""
    const response = await req(
      'GET',
      '/aweme/v1/web/emoji/list/?' + q({})
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        msg: '表情加载失败'
      });
    }
    const items = (decoded.emoji_list || [])
      .filter(item => item && item.display_name && !item.hide)
      .map(item => ({
        displayName: item.display_name,
        url: ((item.emoji_url || {}).url_list || [])[0] || null
      }));
    return JSON.stringify({
      status: businessStatus(decoded, response),
      items: items,
      msg: decoded.status_msg || null
    });
    """#

    static let commentTranslation = #"""
    const response = await req(
      'POST',
      '/aweme/v1/web/comment/translate/?' + q({
        comment_id: commentID,
        target_language: targetLanguage,
        comment_text: text,
        comment_text_extra: '[]'
      }),
      ''
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        code: null,
        text: null,
        msg: '评论翻译没有返回数据'
      });
    }
    return JSON.stringify({
      status: response.s,
      code: decoded.status_code ?? null,
      text: decoded.traslate_comment || decoded.translate_comment || null,
      msg: decoded.status_msg || null
    });
    """#

    static let danmaku = #"""
    const from = typeof startTime === 'undefined' ? '0' : startTime;
    const to = typeof endTime === 'undefined' ? duration : endTime;
    const params = Object.assign({}, base, {
      app_name: 'aweme',
      format: 'json',
      group_id: id,
      item_id: id,
      start_time: from,
      end_time: to,
      duration: duration
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/danmaku/get_v2/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        msg: '弹幕加载失败'
      });
    }
    const items = (decoded.danmaku_list || [])
      .filter(item => item && item.text)
      .map(item => ({
        id: String(item.danmaku_id || ''),
        text: item.text,
        offset: (item.offset_time || 0) / 1000
      }));
    return JSON.stringify({
      status: businessStatus(decoded, response),
      items: items,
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
        status: readStatus(response),
        code: null,
        items: [],
        cursor: '0',
        hasMore: false,
        msg: '搜索服务没有返回数据',
        verify: false
      });
    }
    const entries = Array.isArray(decoded.data) ? decoded.data : [];
    const items = entries
      .filter(entry => entry && entry.type === 1 && entry.aweme_info)
      .map(entry => mapAweme(entry.aweme_info))
      .filter(itemPlayable);
    const users = entries
      .filter(entry => entry && entry.type === 4)
      .flatMap(entry => entry.user_list || [])
      .map(entry => {
        const user = entry && entry.user_info;
        if (!user) return null;
        return {
          uid: user.uid ? String(user.uid) : '',
          secUid: user.sec_uid || '',
          name: user.nickname || '抖音用户',
          avatar: first(user.avatar_thumb) || first(user.avatar_medium),
          signature: user.signature || '',
          followers: user.follower_count || 0,
          ip: user.ip_location || null,
          liveRoomID: user.room_id_str || (user.room_id ? String(user.room_id) : null)
        };
      })
      .filter(user => user && (user.secUid || user.uid));
    const nextSearchID = searchID
      || (decoded.log_pb && decoded.log_pb.impr_id)
      || (decoded.extra && decoded.extra.logid)
      || '';
    return JSON.stringify({
      status: response.s,
      code: decoded.status_code ?? null,
      items,
      users,
      cursor: String(decoded.cursor ?? 0) + '|' + nextSearchID,
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null,
      verify: !!(
        decoded.search_nil_info
        && decoded.search_nil_info.search_nil_type === 'verify_check'
      )
    });
    """#

    static let searchUsers = #"""
    const [offsetValue, searchID] = String(cursor || '0').split('|');
    const params = Object.assign({}, base, {
      search_channel: 'aweme_user_web',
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
      '/aweme/v1/web/discover/search/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: readStatus(response),
        code: null,
        items: [],
        cursor: '0',
        hasMore: false,
        msg: '用户搜索没有返回数据',
        verify: false
      });
    }
    const items = (decoded.user_list || []).map(entry => {
      const user = entry && entry.user_info;
      if (!user) return null;
      return {
        uid: user.uid ? String(user.uid) : '',
        secUid: user.sec_uid || '',
        name: user.nickname || '抖音用户',
        avatar: first(user.avatar_thumb) || first(user.avatar_medium),
        signature: user.signature || '',
        followers: user.follower_count || 0,
        ip: user.ip_location || null,
        liveRoomID: user.room_id_str || (user.room_id ? String(user.room_id) : null)
      };
    }).filter(item => item && (item.secUid || item.uid));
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

    static let searchLive = #"""
    const [offsetValue, searchID] = String(cursor || '0').split('|');
    const params = Object.assign({}, base, {
      search_channel: 'aweme_live',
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
      '/aweme/v1/web/live/search/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: readStatus(response),
        code: null,
        items: [],
        cursor: '0',
        hasMore: false,
        msg: '直播搜索没有返回数据',
        verify: false
      });
    }
    const items = (decoded.data || []).map(entry => {
      const live = entry && entry.lives;
      if (!live) return null;
      const room = typeof live.rawdata === 'string'
        ? parse(live.rawdata)
        : live.rawdata;
      if (!room) return null;
      const stream = room.stream_url || {};
      const owner = room.owner || {};
      const hls = stream.hls_pull_url_map || (stream.hls_pull_url
        ? { [stream.default_resolution || 'HD1']: stream.hls_pull_url }
        : {});
      return {
        id: String(room.id_str || room.id || ''),
        webRID: String(owner.web_rid || ''),
        title: room.title || '',
        owner: owner.nickname || '',
        avatar: first(owner.avatar_thumb),
        cover: first(room.cover),
        viewers: (room.stats && room.stats.user_count_str)
          || room.user_count_str
          || '',
        likes: String((room.stats && room.stats.like_count)
          || room.like_count
          || ''),
        hls,
        ownerSec: owner.sec_uid || null,
        ownerUID: owner.id_str || (owner.id ? String(owner.id) : null),
        ownerFollow: Number(owner.follow_info && owner.follow_info.follow_status) || 0
      };
    }).filter(item => item && item.id && Object.keys(item.hls).length);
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

    static let hotSearch = #"""
    const response = await req(
      'GET',
      '/aweme/v1/web/hot/search/list/?' + q({
        detail_list: '1',
        source: '6',
        board_type: '0',
        board_sub_type: ''
      })
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        msg: '热榜加载失败'
      });
    }
    const words = ((decoded.data || {}).word_list || [])
      .filter(item => item && item.word)
      .map(item => ({
        word: item.word,
        hot: item.hot_value || 0,
        position: item.position ?? null
      }));
    return JSON.stringify({
      status: response.s,
      items: words,
      msg: decoded.status_msg || null
    });
    """#

    static let searchSuggestions = #"""
    const response = await req(
      'GET',
      '/aweme/v1/web/search/sug/?' + q({
        keyword: keyword,
        source: 'aweme_video_web',
        from_group_id: ''
      })
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        msg: '搜索联想加载失败'
      });
    }
    const items = (decoded.sug_list || [])
      .map(item => item && item.content)
      .filter(Boolean);
    return JSON.stringify({
      status: response.s,
      items: items,
      msg: decoded.status_msg || null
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
        status: readStatus(response),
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
      .filter(itemPlayable);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.cursor ?? 0),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let followList = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    const following = kind === 'following';
    const path = following
      ? '/aweme/v1/web/user/following/list/?'
      : '/aweme/v1/web/user/follower/list/?';
    const params = {
      user_id: uid,
      sec_user_id: secUid,
      offset: String(offset || 0),
      min_time: String(minTime || 0),
      max_time: String(maxTime || 0),
      count: '20',
      source_type: following ? '4' : '3',
      gps_access: '0',
      address_book_access: '0'
    };
    if (following) params.is_top = '1';
    const response = await req('GET', path + q(params), null, protectedHeaders);
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        cursor: {
          offset: Number(offset || 0),
          maxTime: Number(maxTime || 0),
          minTime: Number(minTime || 0)
        },
        hasMore: false,
        total: 0,
        msg: '关注关系没有返回数据'
      });
    }
    const entries = (following ? decoded.followings : decoded.followers) || [];
    const items = entries
      .filter(Boolean)
      .map(user => ({
        uid: user.uid ? String(user.uid) : '',
        secUid: user.sec_uid || '',
        name: user.nickname || user.remark_name || '',
        avatar: first(user.avatar_larger) || first(user.avatar_thumb),
        signature: user.signature || ''
      }))
      .filter(user => user.uid || user.secUid);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: {
        offset: Number(offset || 0) + items.length,
        maxTime: Number(decoded.max_time || maxTime || 0),
        minTime: Number(decoded.min_time || minTime || 0)
      },
      hasMore: !!decoded.has_more,
      total: Number(decoded.total || 0),
      msg: decoded.status_msg || null
    });
    """#

    static let selfSecUid = #"""
    const params = Object.assign({}, base, {
      publish_video_strategy_type: '2',
      source: 'channel_pc_web',
      personal_center_strategy: '1'
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/user/profile/self/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        code: null,
        secUid: '',
        msg: '账号信息加载失败'
      });
    }
    return JSON.stringify({
      status: response.s,
      code: decoded.status_code ?? null,
      secUid: (decoded.user && decoded.user.sec_uid) || '',
      msg: decoded.status_msg || null
    });
    """#

    static let selfProfile = #"""
    const params = Object.assign({}, base, {
      publish_video_strategy_type: '2',
      source: 'channel_pc_web',
      personal_center_strategy: '1'
    });
    const response = await req(
      'GET',
      '/aweme/v1/web/user/profile/self/?' + new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        user: null,
        msg: '账号资料加载失败'
      });
    }
    const user = decoded.user || null;
    return JSON.stringify({
      status: businessStatus(decoded, response),
      user: user ? {
        name: user.nickname || '',
        avatar: imageURL(user.avatar_larger) || imageURL(user.avatar_thumb),
        signature: user.signature || '',
        secUid: user.sec_uid || '',
        uid: user.uid ? String(user.uid) : '',
        douyinID: douyinID(user),
        followers: user.follower_count || user.mplatform_followers_count || 0,
        following: user.following_count || 0,
        likes: user.total_favorited || 0,
        works: user.aweme_count || 0,
        ip: user.ip_location || null,
        cover: imageURL(user.cover_url) || imageURL(user.white_cover_url),
        followStatus: 0,
        blocked: false
      } : null,
      msg: decoded.status_msg || null
    });
    """#

    static let library = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    let response;
    if (kind === 'likes') {
      response = await req(
        'GET',
        '/aweme/v1/web/aweme/favorite/?' + new URLSearchParams(Object.assign({}, base, {
          sec_user_id: secUid,
          max_cursor: cursor,
          min_cursor: '0',
          count: '18',
          cut_version: '1'
        })).toString(),
        null,
        protectedHeaders
      );
    } else if (kind === 'collections') {
      response = await req(
        'POST',
        '/aweme/v1/web/aweme/listcollection/?' + q({
          cursor: cursor,
          count: '18'
        }),
        'count=18&cursor=' + cursor,
        Object.assign({}, protectedHeaders, {
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8'
        })
      );
    } else if (kind === 'history') {
      response = await req(
        'GET',
        '/aweme/v1/web/history/read/?' + q({
          max_cursor: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'watchLater') {
      response = await req(
        'GET',
        '/aweme/v1/web/watchlater/list/?' + q({
          cursor: cursor,
          offset: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'posts') {
      response = await req(
        'GET',
        '/aweme/v1/web/aweme/post/?' + new URLSearchParams(Object.assign({}, base, {
          sec_user_id: secUid,
          max_cursor: cursor,
          locate_query: 'false',
          show_live_replay_strategy: '1',
          need_time_list: '1',
          time_list_query: '0',
          whale_cut_token: '',
          cut_version: '1',
          count: '18'
        })).toString(),
        null,
        protectedHeaders
      );
    } else if (kind === 'privatePosts') {
      response = await req(
        'GET',
        '/aweme/v1/web/private/aweme/?' + new URLSearchParams(Object.assign({}, base, {
          max_cursor: cursor,
          min_cursor: '0',
          count: '18'
        })).toString(),
        null,
        protectedHeaders
      );
    } else {
      return JSON.stringify({
        status: -10,
        code: -10,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '不支持的账号列表'
      });
    }
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        code: null,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '账号列表加载失败'
      });
    }
    const items = (decoded.aweme_list || [])
      .filter(aweme => {
        if (!aweme || !aweme.video) return false;
        if (kind !== 'posts') return true;
        return Number(aweme.status && aweme.status.private_status) !== 1;
      })
      .map(mapAweme)
      .filter(itemPlayable);
    return JSON.stringify({
      status: response.s,
      code: decoded.status_code ?? null,
      items: items,
      cursor: String(decoded.max_cursor ?? decoded.cursor ?? cursor),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let collectionTopics = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    let response;
    if (kind === 'mix') {
      response = await req(
        'GET',
        '/aweme/v1/web/mix/listcollection/?' + q({
          cursor: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'series') {
      response = await req(
        'GET',
        '/aweme/v1/web/series/collections/?' + q({
          cursor: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'music') {
      response = await req(
        'GET',
        '/aweme/v1/web/music/listcollection/?' + q({
          cursor: String(Math.max(Number(cursor) || 0, 0)),
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else {
      return JSON.stringify({
        status: -10,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '不支持的收藏专题'
      });
    }
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '收藏专题没有返回数据'
      });
    }
    let items = [];
    if (kind === 'mix') {
      items = (decoded.mix_infos || [])
        .filter(item => item && !(item.status && item.status.status === 4))
        .map(item => ({
          id: String(item.mix_id || ''),
          name: item.mix_name || '',
          cover: imageURL(item.cover_url),
          author: (item.author && item.author.nickname) || '',
          episodes: Number((item.statis && item.statis.updated_to_episode) || 0),
          duration: 0
        }));
    } else if (kind === 'series') {
      items = (decoded.series_infos || [])
        .filter(item => item && !(item.status && [3, 4].includes(item.status.status)))
        .map(item => ({
          id: String(item.series_id || ''),
          name: item.series_name || '',
          cover: imageURL(item.cover_url),
          author: (item.author && item.author.nickname) || '',
          episodes: Number((item.stats && item.stats.updated_to_episode) || 0),
          duration: 0
        }));
    } else {
      items = (decoded.mc_list || []).filter(Boolean).map(item => ({
        id: String(item.id_str || item.id || item.mid || ''),
        name: item.title || '',
        cover: imageURL(item.cover_medium) || imageURL(item.cover_thumb),
        author: item.author || item.owner_nickname || '',
        episodes: 0,
        duration: (Number(item.duration) || 0) / 1000
      }));
    }
    items = items.filter(item => item.id);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.cursor ?? cursor),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let collectionVideos = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    let response;
    if (kind === 'mix') {
      response = await req(
        'GET',
        '/aweme/v1/web/mix/aweme/?' + q({
          mix_id: topicID,
          cursor: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'series') {
      response = await req(
        'GET',
        '/aweme/v1/web/series/aweme/?' + q({
          series_id: topicID,
          pull_type: '2',
          cursor: String(Math.max(Number(cursor) || 0, 0)),
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else if (kind === 'music') {
      response = await req(
        'GET',
        '/aweme/v1/web/music/aweme/?' + q({
          music_id: topicID,
          cursor: cursor,
          count: '20'
        }),
        null,
        protectedHeaders
      );
    } else {
      return JSON.stringify({
        status: -10,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '不支持的收藏专题'
      });
    }
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        cursor: cursor,
        hasMore: false,
        msg: '专题作品没有返回数据'
      });
    }
    const items = (decoded.aweme_list || [])
      .filter(item => item && item.video && !item.is_ads)
      .map(mapAweme)
      .filter(itemPlayable);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.cursor ?? cursor),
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
        status: readStatus(response),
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
        douyinID: douyinID(user),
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
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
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
      '/aweme/v1/web/aweme/post/?' + new URLSearchParams(params).toString(),
      null,
      protectedHeaders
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
      .filter(itemPlayable);
    return JSON.stringify({
      status: response.s,
      items,
      cursor: String(decoded.max_cursor ?? cursor),
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let relatedVideos = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    let response = await req(
      'GET',
      '/aweme/v1/web/aweme/related/?' + q({
        aweme_id: id,
        count: '12',
        filterGids: '',
        refresh_index: '1'
      }),
      null,
      protectedHeaders
    );
    let decoded = parse(response.t);
    let items = decoded ? (decoded.aweme_list || [])
      .filter(aweme => aweme && aweme.video && !aweme.is_ads)
      .map(mapAweme)
      .filter(itemPlayable) : [];
    if (items.length === 0) {
      const alternate = await req(
        'GET',
        '/aweme/v1/web/related/recommend/?' + q({
          related_aweme_id: id,
          related_rt: '1'
        }),
        null,
        protectedHeaders
      );
      const alternateDecoded = parse(alternate.t);
      const alternateItems = alternateDecoded
        ? (alternateDecoded.aweme_list || [])
          .filter(aweme => aweme && aweme.video && !aweme.is_ads)
          .map(mapAweme)
          .filter(itemPlayable)
        : [];
      if (alternateItems.length > 0) {
        response = alternate;
        decoded = alternateDecoded;
        items = alternateItems;
      }
    }
    return JSON.stringify({
      status: response.s === 200 ? 200 : response.s,
      items,
      hasMore: false,
      msg: (decoded && decoded.status_msg) || null
    });
    """#

    static let notices = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    const noticeGroup = typeof group === 'undefined' ? '700' : group;
    const noticeMaxTime = typeof maxTime === 'undefined' ? 0 : maxTime;
    const noticeMarkRead = typeof markRead === 'undefined' ? '0' : markRead;
    const response = await req(
      'GET',
      '/aweme/v1/web/notice/?' + q({
        is_new_notice: '1',
        is_mark_read: noticeMarkRead,
        count: '10',
        notice_group: noticeGroup,
        min_time: '0',
        max_time: String(noticeMaxTime || 0)
      }),
      null,
      protectedHeaders
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        items: [],
        maxTime: noticeMaxTime || 0,
        hasMore: false,
        msg: '消息列表没有返回数据'
      });
    }
    const coverOf = aweme => {
      if (!aweme) return null;
      const video = aweme.video || {};
      return first(video.cover)
        || first(video.origin_cover)
        || imageURL(aweme.images && aweme.images[0])
        || null;
    };
    const rows = [];
    for (const notice of (decoded.notice_list_v2 || decoded.notice_list || [])) {
      const type = Number(notice.type || 0);
      const general = notice.general_notice || {};
      const interactive = notice.interactive_notice || {};
      let name = '';
      let avatar = null;
      let action = general.title || '通知';
      let detail = general.content || '';
      let cover = null;
      let images = null;
      let awemeID = notice.aweme_id ? String(notice.aweme_id) : null;
      if (type === 31 && notice.comment) {
        const comment = notice.comment.comment || {};
        const user = comment.user || {};
        name = user.nickname || '';
        avatar = first(user.avatar_thumb);
        action = comment.reply_id ? '回复了你的评论' : '评论了你';
        detail = comment.text || general.content || '';
        images = (comment.image_list || [])
          .map(image => imageURL(image && image.medium_url)
            || imageURL(image && image.thumb_url)
            || imageURL(image))
          .filter(Boolean);
        cover = coverOf(notice.comment.aweme);
        awemeID = (comment.aweme_id && String(comment.aweme_id))
          || (notice.comment.aweme && notice.comment.aweme.aweme_id
            && String(notice.comment.aweme.aweme_id))
          || awemeID;
      } else if (type === 41 && notice.digg) {
        const users = notice.digg.from_user || [];
        const user = users[0] || {};
        name = user.nickname || '';
        avatar = first(user.avatar_thumb);
        action = '赞了你的作品';
        detail = notice.digg.content || '';
        cover = coverOf(notice.digg.aweme);
        awemeID = (notice.digg.aweme && notice.digg.aweme.aweme_id
          && String(notice.digg.aweme.aweme_id))
          || awemeID;
      } else if ((type === 33 || type === 98) && notice.follow) {
        const user = notice.follow.from_user || {};
        name = user.nickname || '';
        avatar = first(user.avatar_thumb);
        action = type === 98 ? '请求关注你' : '关注了你';
        detail = notice.follow.content || '';
      } else if (type === 45 && notice.at) {
        const user = notice.at.user_info || {};
        name = user.nickname || user.remark_name || '';
        avatar = first(user.avatar_thumb);
        action = Number(notice.at.sub_type || 0) === 2
          ? '在评论中提到了你'
          : '在发布作品时提到了你';
        detail = notice.at.content || general.content || '';
        cover = coverOf(notice.at.aweme);
        awemeID = (notice.at.aweme && notice.at.aweme.aweme_id
          && String(notice.at.aweme.aweme_id))
          || awemeID;
      } else {
        name = general.sender_name || '';
        if (interactive.title) action = interactive.title;
        if (interactive.content) detail = interactive.content;
        cover = imageURL(interactive.image_url);
      }
      const id = String(
        notice.nid_str
        || notice.nid
        || `${type}-${notice.create_time || rows.length}`
      );
      if (!id) continue;
      rows.push({
        id,
        type,
        name,
        avatar,
        action,
        detail,
        cover,
        images: images && images.length ? images : null,
        awemeID,
        time: notice.create_time || 0,
        hasRead: !!(notice.has_read || notice.read_time)
      });
    }
    return JSON.stringify({
      status: response.s,
      items: rows,
      maxTime: decoded.max_time || noticeMaxTime || 0,
      hasMore: !!decoded.has_more,
      msg: decoded.status_msg || null
    });
    """#

    static let videoDetail = #"""
    const protectedHeaders = {
      'x-tt-argus': '1',
      'x-secsdk-csrf-token': 'DOWNGRADE'
    };
    if (typeof dtrait === 'string' && dtrait) {
      protectedHeaders['x-tt-session-dtrait'] = dtrait;
    }
    const response = await req(
      'GET',
      '/aweme/v1/web/aweme/detail/?' + q({
        aweme_id: id
      }),
      null,
      protectedHeaders
    );
    const decoded = parse(response.t);
    const aweme = decoded && (decoded.aweme_detail || decoded.aweme);
    if (!aweme || !aweme.video) {
      return JSON.stringify({
        status: response.t.trim() ? response.s : 403,
        item: null,
        msg: (decoded && decoded.status_msg) || '作品详情没有返回数据'
      });
    }
    return JSON.stringify({
      status: response.s,
      item: mapAweme(aweme),
      msg: decoded.status_msg || null
    });
    """#

    static let followedLive = #"""
    const params = {
      aid: '6383',
      app_name: 'douyin_web',
      live_id: '1',
      device_platform: 'web',
      language: 'zh-CN',
      cookie_enabled: 'true',
      screen_width: '1536',
      screen_height: '864',
      browser_language: 'zh-CN',
      browser_platform: 'Win32',
      browser_name: 'Chrome',
      browser_version: '131.0.0.0',
      channel: 'channel_pc_web',
      enter_from: 'web_homepage_follow',
      scene: 'aweme_pc_follow_top'
    };
    const response = await req(
      'GET',
      'https://live.douyin.com/webcast/web/feed/follow/?' +
        new URLSearchParams(params).toString()
    );
    const decoded = parse(response.t);
    if (!decoded) {
      return JSON.stringify({
        status: response.s === 200 ? 403 : response.s,
        items: [],
        message: '关注直播加载失败'
      });
    }
    if (decoded.status_code) {
      return JSON.stringify({
        status: Number(decoded.status_code) === 8 ? 401 : 403,
        code: decoded.status_code,
        items: [],
        message: decoded.status_msg || '关注直播加载失败'
      });
    }
    const entries = Array.isArray(decoded.data)
      ? decoded.data
      : ((decoded.data && decoded.data.data) || []);
    const items = entries.map(entry => {
      const room = entry && (entry.room || entry.data || entry);
      if (!room) return null;
      const stream = room.stream_url || {};
      const owner = room.owner || {};
      const hls = stream.hls_pull_url_map || (stream.hls_pull_url
        ? { [stream.default_resolution || 'HD1']: stream.hls_pull_url }
        : {});
      return {
        id: String(room.id_str || room.id || ''),
        webRID: String((entry && entry.web_rid) || owner.web_rid || ''),
        title: room.title || '',
        owner: owner.nickname || '',
        avatar: first(owner.avatar_thumb),
        cover: first(room.cover),
        viewers: (room.stats && room.stats.user_count_str)
          || room.user_count_str
          || '',
        likes: String((room.stats && room.stats.like_count)
          || room.like_count
          || ''),
        hls,
        ownerSec: owner.sec_uid || null,
        ownerUID: owner.id_str || (owner.id ? String(owner.id) : null),
        ownerFollow: 1
      };
    }).filter(item => item && item.id && Object.keys(item.hls).length);
    return JSON.stringify({
      status: 200,
      code: decoded.status_code ?? null,
      items,
      message: decoded.status_msg || null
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
        ownerSec: owner.sec_uid || null,
        ownerUID: owner.id_str || (owner.id ? String(owner.id) : null),
        ownerFollow: Number(owner.follow_info && owner.follow_info.follow_status) || 0,
          viewers: (room.stats && room.stats.user_count_str) || room.user_count_str || '',
          likes: String(
            (room.stats && room.stats.like_count)
            || room.like_count
            || ''
          ),
          hls: stream.hls_pull_url_map || (stream.hls_pull_url
            ? { [stream.default_resolution || 'HD1']: stream.hls_pull_url }
            : {})
        };
      })
      .filter(room => room.id && Object.keys(room.hls).length > 0);
    return JSON.stringify({
      status: businessStatus(decoded, response),
      items,
      message: decoded.status_msg || null
    });
    """#

    static let liveChatPoll = #"""
    return (() => {
      const nodes = [
        ...document.querySelectorAll(
          '[class*="chatroom___item"], [data-e2e="chat-message"]'
        )
      ].filter(node => !node.parentElement.closest('[class*="chatroom___item"]'));
      let seq = Number(window.__doutvLiveChatSequence || 0);
      const items = [];
      for (const node of nodes) {
        if (node.dataset.doutvLiveChatSeen) continue;
        const text = String(node.innerText || '')
          .replace(/\s+/g, ' ')
          .trim()
          .slice(0, 240);
        if (!text) continue;
        seq += 1;
        const id = 'dom:' + seq;
        node.dataset.doutvLiveChatSeen = id;
        const separator = text.search(/[：:]/);
        const author = separator > 0 && separator < 32
          ? text.slice(0, separator).replace(/^.*?(\S+)$/, '$1').trim()
          : '';
        const body = separator > 0 && separator < 32
          ? text.slice(separator + 1).trim()
          : text;
        if (!body) continue;
        items.push({ id, author, text: body });
      }
      window.__doutvLiveChatSequence = seq;
      return JSON.stringify(items.slice(-30));
    })()
    """#
}
