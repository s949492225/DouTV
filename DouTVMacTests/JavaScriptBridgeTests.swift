import DouTVCore
import XCTest

@MainActor
final class JavaScriptBridgeTests: XCTestCase {
    func testFeedScriptBuildsSignedQueryAndMapsPlaybackURL() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": 1,
          "aweme_list": [{
            "aweme_id": "7123456789012345678",
            "desc": "JavaScriptCore bridge fixture",
            "create_time": 1765000000,
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 32000,
              "play_addr": {"url_list": ["https://cdn.example/video.mp4"]},
              "origin_cover": {"url_list": ["https://cdn.example/cover.jpg"]}
            },
            "author": {
              "nickname": "bridge-author",
              "sec_uid": "sec-fixture",
              "avatar_thumb": {"url_list": ["https://cdn.example/avatar.jpg"]}
            },
            "text_extra": [{"hashtag_name": "bridge-tag"}],
            "cha_list": [{"cha_name": "fixture-tag"}],
            "statistics": {
              "digg_count": 42,
              "comment_count": 7,
              "collect_count": 3,
              "share_count": 1
            },
            "music": {"title": "fixture music"}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: ["refresh": "3", "pull": "2"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/tab/feed/?"))
                XCTAssertTrue(request.path.contains("browser_name=Safari"))
                XCTAssertTrue(request.path.contains("browser_platform=MacIntel"))
                XCTAssertTrue(request.path.contains("version_code=170400"))
                XCTAssertTrue(request.path.contains("count=10"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 200)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.first?.id, "7123456789012345678")
        XCTAssertEqual(page.items.first?.duration, 32)
        XCTAssertEqual(page.items.first?.author.name, "bridge-author")
        XCTAssertEqual(page.items.first?.play, "https://cdn.example/video.mp4")
        XCTAssertEqual(
            page.items.first?.hashtags,
            ["bridge-tag", "fixture-tag"]
        )
    }

    func testFeedScriptRejectsGalleryAndRecommendationLiveCards() async throws {
        let engine = DouyinJavaScriptEngine()
        let room: [String: Any] = [
            "id_str": "live-100",
            "web_rid": "web-100",
            "title": "海边直播",
            "stream_url": [
                "hls_pull_url_map": [
                    "HD1": "https://cdn.example/live.m3u8"
                ],
                "stream_orientation": 1
            ],
            "owner": [
                "nickname": "海风电台",
                "avatar_thumb": [
                    "url_list": ["https://cdn.example/live-avatar.jpg"]
                ]
            ],
            "cover": [
                "url_list": ["https://cdn.example/live-cover.jpg"]
            ]
        ]
        let roomText = try XCTUnwrap(
            String(
                data: JSONSerialization.data(withJSONObject: room),
                encoding: .utf8
            )
        )
        let fixtureObject: [String: Any] = [
            "status_code": 0,
            "has_more": 0,
            "aweme_list": [
                [
                    "aweme_id": "gallery-1",
                    "desc": "图文作品",
                    "images": [
                        [
                            "url_list": ["https://cdn.example/1.jpg"],
                            "width": 1080,
                            "height": 1920
                        ],
                        [
                            "url_list": ["https://cdn.example/2.jpg"],
                            "width": 1080,
                            "height": 1920
                        ]
                    ],
                    "music": [
                        "title": "背景音乐",
                        "play_url": [
                            "url_list": ["https://cdn.example/music.m4a"]
                        ]
                    ],
                    "author": ["nickname": "图集作者"]
                ],
                [
                    "aweme_id": "live-card-1",
                    "desc": "推荐直播",
                    "cell_room": [
                        "web_rid": "web-100",
                        "rawdata": roomText
                    ]
                ],
                [
                    "aweme_id": "video-only-1",
                    "desc": "普通视频",
                    "video": [
                        "width": 1080,
                        "height": 1920,
                        "duration": 12000,
                        "play_addr": [
                            "url_list": ["https://cdn.example/video-only.mp4"]
                        ],
                        "origin_cover": [
                            "url_list": ["https://cdn.example/video-only.jpg"]
                        ]
                    ],
                    "author": ["nickname": "视频作者"]
                ]
            ]
        ]
        let fixture = try XCTUnwrap(
            String(
                data: JSONSerialization.data(withJSONObject: fixtureObject),
                encoding: .utf8
            )
        )
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: ["refresh": "0", "pull": "0"],
            requestHandler: { request in
                DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items.first?.id, "video-only-1")
        XCTAssertEqual(
            page.items.first?.play,
            "https://cdn.example/video-only.mp4"
        )
    }

    func testFeedScriptUsesLosslessStringIDs() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": 0,
          "aweme_list": [{
            "aweme_id": 7000000000000000001,
            "aweme_id_str": "7000000000000000001",
            "desc": "lossless id",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/lossless.mp4"]}
            },
            "author": {"nickname": "exact-id"}
          }, {
            "aweme_id": 7000000000000000002,
            "desc": "unsafe numeric id without string",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/unsafe.mp4"]}
            },
            "author": {"nickname": "unsafe-id"}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.feed,
            arguments: ["refresh": "1", "pull": "0"],
            requestHandler: { request in
                DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items.first?.id, "7000000000000000001")
    }

    func testPlaybackStatsScriptBuildsStartEvent() async throws {
        let engine = DouyinJavaScriptEngine()
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.playbackStats,
            arguments: [
                "id": "video-100",
                "type": "0"
            ],
            requestHandler: { request in
                XCTAssertEqual(request.method, "POST")
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v2/web/aweme/stats/?")
                )
                XCTAssertEqual(
                    request.body,
                    "aweme_type=0&item_id=video-100&source=0&play_delta=1"
                )
                return DouyinJSResponse(
                    status: 200,
                    body: "",
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["status"] as? Int, 200)
    }

    func testBlockedEmptyReadDoesNotMasqueradeAsSuccessfulComments() async throws {
        let engine = DouyinJavaScriptEngine()
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": "7123456789012345678", "cursor": "0"],
            requestHandler: { _ in
                DouyinJSResponse(
                    status: 200,
                    body: "",
                    url: "https://www.douyin.com/aweme/v1/web/comment/list/",
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["status"] as? Int, 403)
        XCTAssertEqual((object["items"] as? [Any])?.count, 0)
    }

    func testAuthorPostsScriptMapsWorksAndCursor() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": true,
          "max_cursor": 12345,
          "aweme_list": [{
            "aweme_id": "7123456789012345679",
            "desc": "作者作品",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/author.mp4"]},
              "cover": {"url_list": ["https://cdn.example/author-cover.jpg"]}
            },
            "author": {
              "nickname": "author-fixture",
              "sec_uid": "sec-author",
              "avatar_thumb": {"url_list": ["https://cdn.example/author-avatar.jpg"]}
            },
            "statistics": {"digg_count": 12}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorPosts,
            arguments: ["secUid": "sec-author", "cursor": "0"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/aweme/post/?"))
                XCTAssertTrue(request.path.contains("sec_user_id=sec-author"))
                XCTAssertTrue(request.path.contains("version_code=290100"))
                XCTAssertTrue(request.path.contains("from_user_page=1"))
                XCTAssertTrue(request.path.contains("whale_cut_token="))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 200)
        XCTAssertEqual(page.cursor, "12345")
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.first?.id, "7123456789012345679")
        XCTAssertEqual(page.items.first?.author.secUid, "sec-author")
    }

    func testAuthorPostsScriptTreatsEmptyResponseAsBlocked() async throws {
        let engine = DouyinJavaScriptEngine()
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorPosts,
            arguments: ["secUid": "sec-author", "cursor": "0"],
            requestHandler: { request in
                DouyinJSResponse(
                    status: 200,
                    body: "",
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 403)
        XCTAssertTrue(page.items.isEmpty)
    }

    func testLibraryScriptsMapLikesCollectionsAndHistory() async throws {
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": true,
          "max_cursor": 777,
          "aweme_list": [{
            "aweme_id": "7000000000000000099",
            "desc": "账号列表测试",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 16000,
              "play_addr": {"url_list": ["https://cdn.example/library.mp4"]},
              "cover": {"url_list": ["https://cdn.example/library.jpg"]}
            },
            "author": {
              "nickname": "library-author",
              "sec_uid": "library-sec",
              "avatar_thumb": {"url_list": ["https://cdn.example/library-avatar.jpg"]}
            },
            "statistics": {"digg_count": 18}
          }]
        }
        """#

        for kind in DouyinLibraryKind.allCases {
            let engine = DouyinJavaScriptEngine()
            let data = try await engine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.library,
                arguments: [
                    "kind": kind.rawValue,
                    "cursor": "0",
                    "secUid": "self-sec"
                ],
                requestHandler: { request in
                    if kind == .collections {
                        XCTAssertEqual(request.method, "POST")
                        XCTAssertTrue(
                            request.path.hasPrefix(
                                "/aweme/v1/web/aweme/listcollection/?"
                            )
                        )
                        XCTAssertEqual(request.body, "count=18&cursor=0")
                    } else {
                        XCTAssertEqual(request.method, "GET")
                    }
                    if kind == .likes {
                        XCTAssertTrue(
                            request.path.contains(
                                "/aweme/v1/web/aweme/favorite/?"
                            )
                        )
                        XCTAssertTrue(request.path.contains("sec_user_id=self-sec"))
                    } else if kind == .history {
                        XCTAssertTrue(
                            request.path.contains(
                                "/aweme/v1/web/history/read/?"
                            )
                        )
                    } else if kind == .watchLater {
                        XCTAssertTrue(
                            request.path.contains(
                                "/aweme/v1/web/watchlater/list/?"
                            )
                        )
                    }
                    return DouyinJSResponse(
                        status: 200,
                        body: fixture,
                        url: "https://www.douyin.com" + request.path,
                        headers: ""
                    )
                }
            )
            let page = try JSONDecoder().decode(FeedPage.self, from: data)
            XCTAssertEqual(page.status, 200)
            XCTAssertEqual(page.cursor, "777")
            XCTAssertTrue(page.hasMore)
            XCTAssertEqual(page.items.first?.id, "7000000000000000099")
        }
    }

    func testRelationsScriptMapsUsersAndCursor() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "followings": [{
            "uid": "123",
            "sec_uid": "sec-123",
            "nickname": "关注用户",
            "signature": "一条简介",
            "avatar_thumb": {"url_list": ["https://cdn.example/following.jpg"]}
          }],
          "max_time": 88,
          "min_time": 77,
          "total": 1,
          "has_more": false
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.followList,
            arguments: [
                "kind": FeedRelationKind.following.rawValue,
                "uid": "self-uid",
                "secUid": "self-sec",
                "offset": "0",
                "maxTime": "0",
                "minTime": "0",
                "dtrait": "dtrait-fixture"
            ],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/user/following/list/?"
                    )
                )
                XCTAssertTrue(request.path.contains("user_id=self-uid"))
                XCTAssertTrue(request.path.contains("source_type=4"))
                XCTAssertEqual(request.headers["x-tt-argus"], "1")
                XCTAssertEqual(
                    request.headers["x-secsdk-csrf-token"],
                    "DOWNGRADE"
                )
                XCTAssertEqual(
                    request.headers["x-tt-session-dtrait"],
                    "dtrait-fixture"
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedRelationPage.self, from: data)

        XCTAssertEqual(page.items.first?.name, "关注用户")
        XCTAssertEqual(page.items.first?.signature, "一条简介")
        XCTAssertEqual(page.cursor, FeedRelationCursor(offset: 1, maxTime: 88, minTime: 77))
        XCTAssertFalse(page.hasMore)
    }

    func testFollowersScriptUsesFollowerSourceAndMapsUsers() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "followers": [{
            "uid": "456",
            "sec_uid": "sec-456",
            "nickname": "粉丝用户",
            "signature": "粉丝简介",
            "avatar_larger": {"url_list": ["https://cdn.example/follower.jpg"]}
          }],
          "max_time": 66,
          "min_time": 0,
          "total": 21,
          "has_more": true
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.followList,
            arguments: [
                "kind": FeedRelationKind.followers.rawValue,
                "uid": "self-uid",
                "secUid": "self-sec",
                "offset": "0",
                "maxTime": "0",
                "minTime": "0",
                "dtrait": "dtrait-fixture"
            ],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/user/follower/list/?"
                    )
                )
                XCTAssertTrue(request.path.contains("source_type=3"))
                XCTAssertTrue(request.path.contains("user_id=self-uid"))
                XCTAssertEqual(request.headers["x-tt-argus"], "1")
                XCTAssertEqual(
                    request.headers["x-tt-session-dtrait"],
                    "dtrait-fixture"
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedRelationPage.self, from: data)

        XCTAssertEqual(page.items.first?.name, "粉丝用户")
        XCTAssertEqual(page.items.first?.signature, "粉丝简介")
        XCTAssertEqual(page.total, 21)
        XCTAssertEqual(page.cursor, FeedRelationCursor(offset: 1, maxTime: 66, minTime: 0))
        XCTAssertTrue(page.hasMore)
    }

    func testRelatedVideosScriptMapsPlayableFeed() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "aweme_list": [{
            "aweme_id": "7000000000000000777",
            "desc": "相关推荐作品",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/related.mp4"]},
              "cover": {"url_list": ["https://cdn.example/related.jpg"]}
            },
            "author": {"nickname": "相关作者", "sec_uid": "related-sec"},
            "statistics": {"digg_count": 8}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.relatedVideos,
            arguments: [
                "id": "7000000000000000000",
                "dtrait": "dtrait-fixture"
            ],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v1/web/aweme/related/?")
                )
                XCTAssertTrue(
                    request.path.contains("aweme_id=7000000000000000000")
                )
                XCTAssertEqual(request.headers["x-tt-argus"], "1")
                XCTAssertEqual(
                    request.headers["x-tt-session-dtrait"],
                    "dtrait-fixture"
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.items.first?.id, "7000000000000000777")
        XCTAssertEqual(page.items.first?.author.name, "相关作者")
        XCTAssertEqual(page.items.first?.playbackURL?.absoluteString, "https://cdn.example/related.mp4")
    }

    func testRelatedVideosScriptUsesAlternateEndpointAfterEmptyResponse() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "aweme_list": [{
            "aweme_id": "7000000000000000778",
            "desc": "备选相关推荐",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 12000,
              "play_addr": {"url_list": ["https://cdn.example/related-alt.mp4"]}
            },
            "author": {"nickname": "备选作者", "sec_uid": "related-alt-sec"}
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.relatedVideos,
            arguments: ["id": "7000000000000000000"],
            requestHandler: { request in
                if request.path.hasPrefix("/aweme/v1/web/aweme/related/?") {
                    return DouyinJSResponse(
                        status: 200,
                        body: "",
                        url: "https://www.douyin.com" + request.path,
                        headers: ""
                    )
                }
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/related/recommend/?"
                    )
                )
                XCTAssertTrue(
                    request.path.contains(
                        "related_aweme_id=7000000000000000000"
                    )
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.status, 200)
        XCTAssertEqual(page.items.first?.id, "7000000000000000778")
        XCTAssertEqual(
            page.items.first?.playbackURL?.absoluteString,
            "https://cdn.example/related-alt.mp4"
        )
    }

    func testCollectionTopicScriptMapsSeriesAndMusic() async throws {
        let fixtures: [DouyinCollectionKind: String] = [
            .series: #"""
            {
              "status_code": 0,
              "series_infos": [{
                "series_id": "series-1",
                "series_name": "收藏短剧",
                "cover_url": {"url_list": ["https://cdn.example/series.jpg"]},
                "stats": {"updated_to_episode": 12},
                "author": {"nickname": "短剧作者"}
              }],
              "cursor": 20,
              "has_more": false
            }
            """#,
            .music: #"""
            {
              "status_code": 0,
              "mc_list": [{
                "id_str": "music-1",
                "title": "收藏音乐",
                "author": "音乐作者",
                "cover_medium": {"url_list": ["https://cdn.example/music.jpg"]},
                "duration": 42000
              }],
              "cursor": 20,
              "has_more": true
            }
            """#
        ]

        for (kind, fixture) in fixtures {
            let engine = DouyinJavaScriptEngine()
            let data = try await engine.run(
                prelude: DouyinScripts.prelude,
                body: DouyinScripts.collectionTopics,
                arguments: [
                    "kind": kind.rawValue,
                    "cursor": "0",
                    "dtrait": "dtrait-fixture"
                ],
                requestHandler: { request in
                    XCTAssertEqual(request.method, "GET")
                    XCTAssertEqual(request.headers["x-tt-argus"], "1")
                    XCTAssertEqual(
                        request.headers["x-tt-session-dtrait"],
                        "dtrait-fixture"
                    )
                    return DouyinJSResponse(
                        status: 200,
                        body: fixture,
                        url: "https://www.douyin.com" + request.path,
                        headers: ""
                    )
                }
            )
            let page = try JSONDecoder().decode(
                DouyinCollectionTopicPage.self,
                from: data
            )

            XCTAssertEqual(page.items.count, 1)
            XCTAssertFalse(page.items[0].name.isEmpty)
            XCTAssertNotNil(page.items[0].cover)
            XCTAssertEqual(page.cursor, "20")
        }
    }

    func testCollectionVideoScriptMapsSeriesEpisodes() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "aweme_list": [{
            "aweme_id": "7000000000000000888",
            "desc": "短剧第 1 集",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 30000,
              "play_addr": {"url_list": ["https://cdn.example/series.mp4"]},
              "cover": {"url_list": ["https://cdn.example/series.jpg"]}
            },
            "author": {"nickname": "短剧作者", "sec_uid": "series-sec"},
            "statistics": {"digg_count": 18}
          }],
          "cursor": 20,
          "has_more": true
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.collectionVideos,
            arguments: [
                "kind": DouyinCollectionKind.series.rawValue,
                "topicID": "series-1",
                "cursor": "0",
                "dtrait": "dtrait-fixture"
            ],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v1/web/series/aweme/?")
                )
                XCTAssertTrue(request.path.contains("series_id=series-1"))
                XCTAssertEqual(request.headers["x-tt-argus"], "1")
                XCTAssertEqual(
                    request.headers["x-tt-session-dtrait"],
                    "dtrait-fixture"
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(FeedPage.self, from: data)

        XCTAssertEqual(page.items.first?.id, "7000000000000000888")
        XCTAssertEqual(page.items.first?.desc, "短剧第 1 集")
        XCTAssertEqual(page.cursor, "20")
        XCTAssertTrue(page.hasMore)
    }

    func testNoticesScriptMapsInteractionAndRelatedWork() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "notice_list_v2": [{
            "nid_str": "notice-1",
            "type": 31,
            "create_time": 1765000000,
            "comment": {
              "comment": {
                "cid": "comment-1",
                "text": "评论了你的作品",
                "aweme_id": "7000000000000000999",
                "image_list": [{
                  "thumb_url": {"url_list": ["https://cdn.example/notice-image.jpg"]}
                }],
                "user": {
                  "nickname": "消息用户",
                  "avatar_thumb": {"url_list": ["https://cdn.example/notice-avatar.jpg"]}
                }
              },
              "aweme": {
                "aweme_id": "7000000000000000999",
                "video": {
                  "cover": {"url_list": ["https://cdn.example/notice-cover.jpg"]}
                }
              }
            }
          }],
          "max_time": 1765000000,
          "has_more": true
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.notices,
            arguments: ["group": "700", "maxTime": "0"],
            requestHandler: { request in
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/notice/?"))
                XCTAssertTrue(request.path.contains("notice_group=700"))
                XCTAssertTrue(request.path.contains("is_mark_read=0"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(DouyinNoticePage.self, from: data)

        XCTAssertEqual(page.items.first?.name, "消息用户")
        XCTAssertEqual(page.items.first?.awemeID, "7000000000000000999")
        XCTAssertEqual(page.items.first?.images, ["https://cdn.example/notice-image.jpg"])
        XCTAssertEqual(page.items.first?.cover, "https://cdn.example/notice-cover.jpg")
        XCTAssertTrue(page.hasMore)
    }

    func testCommentRepliesScriptMapsNestedReplies() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "comments": [{
            "cid": "reply-1",
            "text": "大屏看确实更清楚",
            "create_time": 1765000100,
            "digg_count": 12,
            "reply_to_username": "晚风收藏家",
            "user": {
              "nickname": "海边散步",
              "avatar_thumb": {"url_list": ["https://cdn.example/reply-avatar.jpg"]}
            },
            "image_list": [{
              "thumb_url": {"url_list": ["https://cdn.example/reply-image.jpg"]}
            }]
          }],
          "cursor": 10,
          "has_more": true,
          "total": 18
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.commentReplies,
            arguments: [
                "id": "7000000000000000001",
                "commentID": "comment-1",
                "cursor": "0"
            ],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v2/web/comment/list/reply/?")
                )
                XCTAssertTrue(request.path.contains("comment_id=comment-1"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(CommentPage.self, from: data)

        XCTAssertEqual(page.items.first?.id, "reply-1")
        XCTAssertEqual(page.items.first?.replyToName, "晚风收藏家")
        XCTAssertEqual(page.items.first?.images, ["https://cdn.example/reply-image.jpg"])
        XCTAssertEqual(page.cursor, 10)
        XCTAssertEqual(page.total, 18)
        XCTAssertTrue(page.hasMore)
    }

    func testVideoDetailScriptMapsNotifiedWork() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "aweme_detail": {
            "aweme_id": "7000000000000000999",
            "desc": "消息关联作品",
            "video": {
              "width": 1080,
              "height": 1920,
              "duration": 16000,
              "play_addr": {"url_list": ["https://cdn.example/notice.mp4"]},
              "cover": {"url_list": ["https://cdn.example/notice.jpg"]}
            },
            "author": {"nickname": "消息作者", "sec_uid": "notice-sec"},
            "statistics": {"digg_count": 9}
          }
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.videoDetail,
            arguments: ["id": "7000000000000000999"],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v1/web/aweme/detail/?")
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let item = try XCTUnwrap(object["item"] as? [String: Any])

        XCTAssertEqual(item["id"] as? String, "7000000000000000999")
        XCTAssertEqual(item["desc"] as? String, "消息关联作品")
    }

    func testSelfProfileScriptExposesSecUID() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "user": {"sec_uid": "self-sec", "nickname": "self"}
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.selfSecUid,
            arguments: [:],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/user/profile/self/?"
                    )
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["status"] as? Int, 200)
        XCTAssertEqual(object["secUid"] as? String, "self-sec")
    }

    func testSelfProfileScriptMapsAccountIdentity() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "user": {
            "nickname": "我的账号",
            "sec_uid": "self-sec",
            "uid": "12345",
            "signature": "账号简介",
            "avatar_thumb": {"url_list": ["https://cdn.example/self-avatar.jpg"]},
            "cover_url": [{"url_list": ["https://cdn.example/self-cover.jpg"]}],
            "following_count": 12,
            "follower_count": 34,
            "total_favorited": 56,
            "aweme_count": 7,
            "ip_location": "上海"
          }
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.selfProfile,
            arguments: [:],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/user/profile/self/?"
                    )
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let user = try XCTUnwrap(object["user"] as? [String: Any])

        XCTAssertEqual(user["name"] as? String, "我的账号")
        XCTAssertEqual(user["avatar"] as? String, "https://cdn.example/self-avatar.jpg")
        XCTAssertEqual(user["followers"] as? Int, 34)
        XCTAssertEqual(user["works"] as? Int, 7)
    }

    func testLiveAccountLibrariesWhenAuthenticated() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        guard client.sessionCookies.isLoggedIn else {
            throw XCTSkip("Account library integration requires a local authenticated Douyin session")
        }

        for kind in DouyinLibraryKind.allCases {
            let page = try await client.fetchLibraryPage(kind)
            XCTAssertEqual(page.status, 200)
            XCTAssertNotNil(page.cursor)
        }
    }

    func testAuthorProfileMapsBannerBioAndMetrics() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "user": {
            "nickname": "资料作者",
            "signature": "记录海岸、城市和日常光影。",
            "sec_uid": "sec-profile",
            "uid": 123456789,
            "avatar_larger": {"url_list": ["https://cdn.example/avatar-large.jpg"]},
            "cover_url": [{"url_list": ["https://cdn.example/author-banner.jpg"]}],
            "follower_count": 246800,
            "following_count": 55,
            "total_favorited": 2162000,
            "aweme_count": 46,
            "ip_location": "IP 属地：上海",
            "follow_status": 1,
            "is_block": false
          }
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.authorProfile,
            arguments: ["secUid": "sec-profile"],
            requestHandler: { request in
                XCTAssertEqual(request.method, "GET")
                XCTAssertTrue(
                    request.path.hasPrefix("/aweme/v1/web/user/profile/other/?")
                )
                XCTAssertTrue(request.path.contains("sec_user_id=sec-profile"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let userData = try JSONSerialization.data(
            withJSONObject: try XCTUnwrap(object["user"])
        )
        let profile = try JSONDecoder().decode(FeedUserProfile.self, from: userData)

        XCTAssertEqual(profile.name, "资料作者")
        XCTAssertEqual(profile.signature, "记录海岸、城市和日常光影。")
        XCTAssertEqual(profile.cover, "https://cdn.example/author-banner.jpg")
        XCTAssertEqual(profile.followers, 246_800)
        XCTAssertEqual(profile.following, 55)
        XCTAssertEqual(profile.likes, 2_162_000)
        XCTAssertEqual(profile.works, 46)
        XCTAssertTrue(profile.isFollowing)
    }

    func testLegacyAuthorProfileMapsBioCountersAndAvatar() throws {
        let data = Data(
            #"""
            {
              "status_code": 0,
              "user_info": {
                "nickname": "legacy-author",
                "signature": "记录公开主页里的日常。",
                "sec_uid": "legacy-sec",
                "avatar_medium": {
                  "url_list": ["https://cdn.example/legacy-avatar.jpg"]
                },
                "following_count": 96,
                "mplatform_followers_count": 186000,
                "total_favorited": "1280000",
                "aweme_count": 42,
                "follow_status": 1
              }
            }
            """#.utf8
        )

        let profile = try DouyinClient.parseLegacyAuthorProfile(
            data,
            fallbackSecUid: "fallback-sec"
        )

        XCTAssertEqual(profile.name, "legacy-author")
        XCTAssertEqual(profile.signature, "记录公开主页里的日常。")
        XCTAssertEqual(profile.avatar, "https://cdn.example/legacy-avatar.jpg")
        XCTAssertEqual(profile.following, 96)
        XCTAssertEqual(profile.followers, 186_000)
        XCTAssertEqual(profile.likes, 1_280_000)
        XCTAssertEqual(profile.works, 42)
        XCTAssertTrue(profile.isFollowing)
    }

    func testCommentScriptMapsNestedReplyTarget() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "comments": [{
            "cid": "7300000000000000001",
            "text": "回复内容",
            "create_time": 1765000000,
            "reply_comment_total": 0,
            "reply_to_username": "原评论作者",
            "image_list": [{
              "medium_url": {"url_list": ["https://cdn.example/comment-image.jpg"]}
            }],
            "user": {
              "nickname": "回复者",
              "avatar_thumb": {"url_list": ["https://cdn.example/replier.jpg"]}
            }
          }],
          "cursor": 1,
          "has_more": false,
          "total": 1
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.comments,
            arguments: ["id": "7300000000000000000", "cursor": "0"],
            requestHandler: { request in
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/comment/list/?"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(CommentPage.self, from: data)

        XCTAssertEqual(page.items.first?.name, "回复者")
        XCTAssertEqual(page.items.first?.replyToName, "原评论作者")
        XCTAssertEqual(
            page.items.first?.images,
            ["https://cdn.example/comment-image.jpg"]
        )
    }

    func testCommentTranslationScriptMapsText() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "traslate_comment": "这是翻译后的评论"
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.commentTranslation,
            arguments: [
                "commentID": "comment-1",
                "text": "translated comment",
                "targetLanguage": "zh"
            ],
            requestHandler: { request in
                XCTAssertEqual(request.method, "POST")
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/comment/translate/?"
                    )
                )
                XCTAssertTrue(request.path.contains("comment_id=comment-1"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["text"] as? String, "这是翻译后的评论")
    }

    func testCommentEmojiScriptMapsOfficialNames() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "emoji_list": [
            {
              "display_name": "[微笑]",
              "hide": false,
              "emoji_url": {"url_list": ["https://cdn.example/smile.png"]}
            },
            {
              "display_name": "[隐藏]",
              "hide": true,
              "emoji_url": {"url_list": ["https://cdn.example/hidden.png"]}
            }
          ]
        }
        """#
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.commentEmoji,
            arguments: [:],
            requestHandler: { request in
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/emoji/list/?"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let items = try XCTUnwrap(object["items"] as? [[String: Any]])

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?["displayName"] as? String, "[微笑]")
    }

    func testDanmakuScriptMapsTimedItems() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "danmaku_list": [
            {"danmaku_id": "88", "text": "这里的镜头很好", "offset_time": 12500},
            {"danmaku_id": "89", "text": "电视上看很舒服", "offset_time": 24000}
          ]
        }
        """#
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.danmaku,
            arguments: [
                "id": "7000000000000000001",
                "duration": "72000",
                "startTime": "30000",
                "endTime": "60000"
            ],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/danmaku/get_v2/?"
                    )
                )
                XCTAssertTrue(request.path.contains("start_time=30000"))
                XCTAssertTrue(request.path.contains("end_time=60000"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let items = try XCTUnwrap(object["items"] as? [[String: Any]])

        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.first?["text"] as? String, "这里的镜头很好")
        XCTAssertEqual(items.first?["offset"] as? Double, 12.5)
    }

    func testLiveChatPollMarksRenderedMessagesAsSeen() async throws {
        let engine = DouyinJavaScriptEngine()
        let dom = #"""
        const node = {
          innerText: '晚风收藏家：今晚的画面很好',
          parentElement: { closest: function() { return null; } },
          dataset: {}
        };
        const document = {
          querySelectorAll: function() { return [node]; }
        };
        const window = { __doutvLiveChatSequence: 0 };
        """#
        let data = try await engine.run(
            prelude: dom,
            body: DouyinScripts.liveChatPoll,
            arguments: [:],
            requestHandler: { _ in
                DouyinJSResponse(status: 200, body: "", url: "", headers: "")
            }
        )
        let items = try JSONDecoder().decode(
            [DouyinLiveChatSeed].self,
            from: data
        )

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.author, "晚风收藏家")
        XCTAssertEqual(items.first?.text, "今晚的画面很好")
        XCTAssertEqual(items.first?.id, "dom:1")
    }

    func testJavaScriptExceptionIsSurfaced() async {
        let engine = DouyinJavaScriptEngine()

        do {
            _ = try await engine.run(
                prelude: "",
                body: "throw new Error('intentional');",
                arguments: [:],
                requestHandler: { _ in
                    DouyinJSResponse(status: 200, body: "", url: "", headers: "")
                }
            )
            XCTFail("Expected the JavaScript exception to be surfaced")
        } catch {
            XCTAssertNotNil(error.localizedDescription)
        }
    }

    func testSearchScriptMapsResultsAndCursor() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "has_more": true,
          "cursor": 20,
          "log_pb": {"impr_id": "search-fixture"},
          "data": [{
            "type": 1,
            "aweme_info": {
              "aweme_id": "7000000000000000002",
              "desc": "搜索测试作品",
              "video": {
                "width": 1920,
                "height": 1080,
                "duration": 15000,
                "play_addr": {"url_list": ["https://cdn.example/search.mp4"]}
              },
              "author": {"nickname": "search-author"},
              "statistics": {"digg_count": 9}
            }
          }]
        }
        """#

        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.search,
            arguments: ["keyword": "风景", "cursor": "0"],
            requestHandler: { request in
                XCTAssertTrue(request.path.contains("/aweme/v1/web/general/search/single/?"))
                XCTAssertTrue(request.path.contains("keyword=%E9%A3%8E%E6%99%AF"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let page = try JSONDecoder().decode(DouyinSearchPage.self, from: data)

        XCTAssertEqual(page.items.first?.id, "7000000000000000002")
        XCTAssertEqual(page.cursor, "20|search-fixture")
        XCTAssertTrue(page.hasMore)
    }

    func testHotSearchScriptMapsWords() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "data": {
            "word_list": [
              {"word": "城市夜景", "hot_value": 11003000, "position": 1},
              {"word": "海边日落", "hot_value": 10098000, "position": 2}
            ]
          }
        }
        """#
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.hotSearch,
            arguments: [:],
            requestHandler: { request in
                XCTAssertTrue(
                    request.path.hasPrefix(
                        "/aweme/v1/web/hot/search/list/?"
                    )
                )
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let items = try XCTUnwrap(object["items"] as? [[String: Any]])

        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.first?["word"] as? String, "城市夜景")
        XCTAssertEqual(items.first?["hot"] as? Int, 11_003_000)
    }

    func testSearchSuggestionScriptMapsWords() async throws {
        let engine = DouyinJavaScriptEngine()
        let fixture = #"""
        {
          "status_code": 0,
          "sug_list": [
            {"content": "城市夜景"},
            {"content": "城市夜景 航拍"}
          ]
        }
        """#
        let data = try await engine.run(
            prelude: DouyinScripts.prelude,
            body: DouyinScripts.searchSuggestions,
            arguments: ["keyword": "城市"],
            requestHandler: { request in
                XCTAssertTrue(request.path.hasPrefix("/aweme/v1/web/search/sug/?"))
                XCTAssertTrue(request.path.contains("keyword=%E5%9F%8E%E5%B8%82"))
                return DouyinJSResponse(
                    status: 200,
                    body: fixture,
                    url: "https://www.douyin.com" + request.path,
                    headers: ""
                )
            }
        )
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(
            object["items"] as? [String],
            ["城市夜景", "城市夜景 航拍"]
        )
    }

    func testCookieStoreCapturesAnonymousIdentity() throws {
        let suite = "JavaScriptBridgeTests.cookie-capture.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let response = try XCTUnwrap(HTTPURLResponse(
            url: URL(string: "https://www.douyin.com/")!,
            statusCode: 200,
            httpVersion: "HTTP/2",
            headerFields: [
                "Set-Cookie": "__ac_nonce=abc123; Path=/; Secure",
                "X-Ms-Token": "token-from-header"
            ]
        ))
        let store = DouyinCookieStore(defaults: defaults)

        store.merge(response)

        XCTAssertEqual(store.value("__ac_nonce"), "abc123")
        XCTAssertEqual(store.value("msToken"), "token-from-header")
        XCTAssertTrue(store.header.contains("__ac_nonce=abc123"))
    }

    func testAnonymousFingerprintUsesExpectedShape() {
        let fingerprint = DouyinRandom.verifyFingerprint()

        XCTAssertNotNil(
            fingerprint.range(
                of: #"^verify_[A-Za-z0-9]{8}_[A-Za-z0-9]{8}_[A-Za-z0-9]{4}_[A-Za-z0-9]{4}_[A-Za-z0-9]{11}$"#,
                options: .regularExpression
            )
        )
    }

    func testPersistedFeedSessionSkipsBootstrapDocumentRequests() async throws {
        let suite = "JavaScriptBridgeTests.fast-session.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cookies = DouyinCookieStore(defaults: defaults)
        cookies.set("ttwid", "persisted-ttwid")
        cookies.set("webid", "123456789")
        cookies.set("msToken", String(repeating: "m", count: 107))
        cookies.set("s_v_web_id", DouyinRandom.verifyFingerprint())
        cookies.set("UIFID_TEMP", String(repeating: "a", count: 160))

        RecordingURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = DouyinClient(
            session: session,
            sessionCookies: cookies
        )

        try await client.prepare()

        XCTAssertEqual(RecordingURLProtocol.requestCount, 0)
    }

    func testFailedBootstrapRecordsPathOnlyLatencyMetrics() async throws {
        let suite = "JavaScriptBridgeTests.metrics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        RecordingURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        let client = DouyinClient(
            session: URLSession(configuration: configuration),
            sessionCookies: DouyinCookieStore(defaults: defaults)
        )

        try await client.prepare()

        XCTAssertFalse(client.requestLatencies.isEmpty)
        XCTAssertTrue(
            client.requestLatencies.allSatisfy {
                $0.path.hasPrefix("/") && !$0.path.contains("?")
            }
        )
    }

    func testLiveRecommendationFeedWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()

        let page = try await client.fetchFeed()

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(page.items.isEmpty)
        XCTAssertNotNil(page.items.first?.playbackURL)
        XCTAssertFalse(page.items.first?.id.isEmpty ?? true)
        XCTAssertTrue(page.items.allSatisfy(\.isPlayable))
        XCTAssertFalse(page.items.contains { $0.id.hasPrefix("live_") })
        if let first = page.items.first {
            await client.reportWatch(first)
            XCTAssertTrue(
                client.requestLatencies.contains {
                    $0.path == "/aweme/v2/web/aweme/stats"
                        && $0.statusCode == 200
                }
            )
        }
        if client.isLoggedIn, let first = page.items.first {
            let comments = try await client.fetchComments(first)
            XCTAssertEqual(comments.status, 200)
            XCTAssertGreaterThanOrEqual(comments.total, comments.items.count)
        }

        if let mediaURL = page.items.first?.playbackURL {
            var request = URLRequest(url: mediaURL)
            request.setValue(
                DouyinQueryBuilder.userAgent,
                forHTTPHeaderField: "User-Agent"
            )
            request.setValue("https://www.douyin.com/", forHTTPHeaderField: "Referer")
            request.setValue("bytes=0-2047", forHTTPHeaderField: "Range")
            let (mediaData, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            XCTAssertTrue(status == 200 || status == 206, "Unexpected media status \(status)")
            XCTAssertFalse(mediaData.isEmpty)
        }
    }

    func testLiveRecommendationPagesMergeWithoutDuplicateIDsWhenEnabled()
        async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        var excluded = Set<String>()
        var collected: [FeedItem] = []

        var pageSizes: [Int] = []
        for _ in 0..<3 {
            let page = try await client.fetchFeed()
            XCTAssertFalse(
                page.items.isEmpty,
                "A non-empty refresh-index page should remain readable"
            )
            pageSizes.append(page.items.count)
            let fresh = RecommendationFeedPolicy.eligible(
                page.items,
                excluding: excluded
            )
            collected.append(contentsOf: fresh)
            excluded.formUnion(page.items.map(\.id))
        }

        XCTAssertEqual(pageSizes.count, 3)
        XCTAssertFalse(collected.isEmpty)
        print("RECOMMENDATION_PAGE_SIZES \(pageSizes)")
        XCTAssertEqual(
            Set(collected.map(\.id)).count,
            collected.count,
            "Merged recommendation pages must not expose duplicate work IDs"
        )
        XCTAssertTrue(collected.allSatisfy(\.isPlayable))
    }

    func testLiveAuthorProfileFallsBackToFeedDetailsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        let page = try await client.fetchFeed()

        var enrichedProfile: FeedUserProfile?
        for item in page.items.prefix(8) {
            guard
                let secUid = item.author.secUid,
                let profile = try? await client.fetchAuthorProfile(secUid: secUid)
            else {
                continue
            }
            if profile.avatar?.isEmpty == false, !profile.signature.isEmpty {
                enrichedProfile = profile
                break
            }
        }

        let profile = try XCTUnwrap(
            enrichedProfile,
            "Expected live feed author data to provide profile fallback details"
        )
        XCTAssertFalse(profile.name.isEmpty)
        XCTAssertFalse(profile.secUid.isEmpty)
        XCTAssertTrue(profile.followers > 0 || profile.following > 0)
        XCTAssertTrue(profile.likes > 0 || profile.works > 0)
    }

    func testLiveAuthorWorksWithSecSDKWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        guard client.isLoggedIn else {
            throw XCTSkip(
                "Author works require an authenticated Douyin web session"
            )
        }
        let page = try await client.fetchFeed()
        for item in page.items.prefix(6) {
            guard let secUid = item.author.secUid else { continue }
            let first = try await client.fetchAuthorPosts(secUid: secUid)
            guard first.status == 200,
                  !first.items.isEmpty,
                  first.hasMore,
                  let cursor = first.cursor else {
                continue
            }

            try await Task.sleep(for: .seconds(1))
            let second = try await client.fetchAuthorPosts(
                secUid: secUid,
                cursor: cursor
            )
            XCTAssertEqual(second.status, 200)
            XCTAssertFalse(second.items.isEmpty)
            XCTAssertNotEqual(second.cursor, cursor)
            XCTAssertTrue(
                Set(first.items.map(\.id))
                    .isDisjoint(with: Set(second.items.map { $0.id }))
            )
            return
        }
        XCTFail("No authenticated author returned two non-empty work pages")
    }

    func testLiveLoginQRCodeWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let suite = "JavaScriptBridgeTests.live-login.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let client = DouyinClient(
            sessionCookies: DouyinCookieStore(defaults: defaults)
        )
        let login = DouyinLoginCoordinator(client: client)

        await login.start()

        XCTAssertEqual(login.phase, .waiting)
        XCTAssertNotNil(login.qrImageData)
        XCTAssertGreaterThan(login.qrImageData?.count ?? 0, 100)
        login.cancel()
    }

    func testLiveRoomsWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()

        let page = try await client.fetchLive()
        let room = try XCTUnwrap(page.items.first)

        XCTAssertEqual(page.status, 200)
        XCTAssertFalse(page.items.isEmpty)
        XCTAssertNotNil(room.bestHLS)

        let resolved = await DouyinLiveStreamResolver.shared.resolve(room)
        let upgraded = try XCTUnwrap(
            resolved,
            "The live enter endpoint should provide a current HLS map"
        )
        let manifestURL = try XCTUnwrap(upgraded.bestHLS)
        var request = URLRequest(url: manifestURL)
        for (name, value) in DouyinLivePlaybackHeaders.values(webRID: upgraded.webRID) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        let body = String(decoding: data.prefix(64), as: UTF8.self)

        XCTAssertTrue(status == 200 || status == 206, "Unexpected HLS status \(status)")
        XCTAssertTrue(body.contains("#EXTM3U"), "Live HLS manifest was not returned")
    }

    func testLiveDanmakuWindowsReadWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["DOUTV_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set DOUTV_LIVE_TEST=1 to run the live Douyin integration test")
        }
        let client = DouyinClient()
        let feed = try await client.fetchFeed()
        var acceptedDanmaku = 0
        var nonemptyDanmaku = 0
        var positiveOffsetCount = 0
        var maximumOffset: Double = 0
        var firstVisibleOffsets: [Double] = []
        var lastError: Error?

        for item in feed.items.prefix(6) {
            do {
                let duration = Int(max(item.duration, 15) * 1_000)
                let items = try await client.fetchDanmaku(
                    for: item,
                    durationMilliseconds: duration,
                    startMilliseconds: 0,
                    endMilliseconds: min(duration, 30_000)
                )
                acceptedDanmaku += 1
                if !items.isEmpty {
                    nonemptyDanmaku += 1
                }
                let positiveOffsets = items
                    .map(\.offset)
                    .filter { $0.isFinite && $0 > 0 }
                positiveOffsetCount += positiveOffsets.count
                maximumOffset = max(
                    maximumOffset,
                    positiveOffsets.max() ?? 0
                )
                if firstVisibleOffsets.isEmpty {
                    firstVisibleOffsets = Array(
                        items.prefix(60).map(\.offset)
                    )
                    print(
                        "LIVE_DANMAKU_FIRST_60 " +
                        firstVisibleOffsets.prefix(20).map {
                            String(format: "%.3f", $0)
                        }.joined(separator: ",")
                    )
                }
            } catch {
                lastError = error
            }
        }

        XCTAssertGreaterThan(
            acceptedDanmaku,
            0,
            lastError?.localizedDescription ?? "No danmaku response was accepted"
        )
        XCTAssertGreaterThan(
            nonemptyDanmaku,
            0,
            "Every accepted danmaku window was empty"
        )
        XCTAssertGreaterThan(
            positiveOffsetCount,
            0,
            "Danmaku returned without any usable non-zero timing offset"
        )
        XCTAssertGreaterThan(
            Set(firstVisibleOffsets.map {
                Int($0.rounded(.down))
            }).count,
            1,
            "The first danmaku panel page collapses to one displayed timestamp"
        )
        print(
            "LIVE_DANMAKU accepted=\(acceptedDanmaku) " +
            "danmakuNonempty=\(nonemptyDanmaku) " +
            "positiveOffsets=\(positiveOffsetCount) " +
            "maxOffset=\(maximumOffset)"
        )
    }

}

private final class RecordingURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var count = 0

    static var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    static func reset() {
        lock.lock()
        count = 0
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.lock.lock()
        Self.count += 1
        Self.lock.unlock()
        client?.urlProtocol(
            self,
            didFailWithError: URLError(.badServerResponse)
        )
    }

    override func stopLoading() {}
}
