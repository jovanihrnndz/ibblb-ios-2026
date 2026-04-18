//
//  YouTubePlayerView.swift
//  IBBLB
//
//  SwiftUI YouTube player (WKWebView) that accepts a YouTube video ID
//

import SwiftUI

#if canImport(WebKit) && canImport(UIKit)
import UIKit
import WebKit

struct YouTubePlayerView: UIViewRepresentable {
    let videoID: String
    var autoplay: Bool = false
    var startSeconds: Int = 0
    var mute: Bool = false
    var loop: Bool = false
    var controls: Bool = true
    var playsInline: Bool = true
    var onPlayingStateChanged: ((Bool) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "youtubePlayerState")
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        if #available(iOS 15.0, *) {
            config.allowsPictureInPictureMediaPlayback = true
        }

        let preferences = WKWebpagePreferences()
        preferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences = preferences
        config.preferences.javaScriptCanOpenWindowsAutomatically = false

        context.coordinator.onPlayingStateChanged = onPlayingStateChanged
        config.userContentController.add(context.coordinator, name: "youtubePlayerState")

        let stateScript = WKUserScript(
            source: """
            (function() {
                function attachVideoListeners() {
                    var videos = document.querySelectorAll('video');
                    for (var i = 0; i < videos.length; i++) {
                        var v = videos[i];
                        if (v._ibblbAttached) continue;
                        v._ibblbAttached = true;
                        v.addEventListener('play', function() {
                            try { window.webkit.messageHandlers.youtubePlayerState.postMessage(1); } catch(e) {}
                        });
                        v.addEventListener('pause', function() {
                            try { window.webkit.messageHandlers.youtubePlayerState.postMessage(2); } catch(e) {}
                        });
                        v.addEventListener('ended', function() {
                            try { window.webkit.messageHandlers.youtubePlayerState.postMessage(0); } catch(e) {}
                        });
                        v.addEventListener('waiting', function() {
                            try { window.webkit.messageHandlers.youtubePlayerState.postMessage(3); } catch(e) {}
                        });
                    }
                }
                attachVideoListeners();
                var poll = setInterval(attachVideoListeners, 500);
                setTimeout(function() { clearInterval(poll); }, 30000);

                window.addEventListener('message', function(event) {
                    try {
                        var data = JSON.parse(event.data);
                        if (data.event === 'onStateChange') {
                            window.webkit.messageHandlers.youtubePlayerState.postMessage(data.info);
                        }
                    } catch(e) {}
                });
            })();
            """,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(stateScript)

        if #available(iOS 14.0, *) {
            config.websiteDataStore = .default()
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.isScrollEnabled = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        webView.navigationDelegate = context.coordinator

        context.coordinator.currentVideoID = videoID
        load(videoID: videoID, into: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onPlayingStateChanged = onPlayingStateChanged
        if context.coordinator.currentVideoID != videoID {
            context.coordinator.currentVideoID = videoID
            load(videoID: videoID, into: webView)
        }
    }

    private func load(videoID: String, into webView: WKWebView) {
        let html = htmlString(for: videoID)
        let baseURL = URL(string: "https://www.youtube-nocookie.com")!
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    private func htmlString(for videoID: String) -> String {
        let auto = autoplay ? 1 : 0
        let c = controls ? 1 : 0
        let inline = playsInline ? 1 : 0
        let m = mute ? 1 : 0
        let s = max(0, startSeconds)
        let l = loop ? 1 : 0
        let playlistParam = loop ? "&playlist=\(videoID)" : ""
        let src = """
        https://www.youtube-nocookie.com/embed/\(videoID)?autoplay=\(auto)&controls=\(c)&playsinline=\(inline)&start=\(s)&mute=\(m)&loop=\(l)\(playlistParam)&rel=0&modestbranding=1&enablejsapi=1
        """

        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0, user-scalable=no">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' https://www.youtube.com https://www.youtube-nocookie.com https://s.ytimg.com; frame-src 'self' https://www.youtube.com https://www.youtube-nocookie.com; style-src 'unsafe-inline'; img-src https://i.ytimg.com https://s.ytimg.com; connect-src https://www.youtube.com https://www.youtube-nocookie.com;">
            <style>
                * { margin: 0; padding: 0; box-sizing: border-box; }
                html, body { width: 100%; height: 100%; background: #000; overflow: hidden; }
                iframe { width: 100%; height: 100%; border: 0; }
            </style>
        </head>
        <body>
            <iframe
                src="\(src)"
                frameborder="0"
                sandbox="allow-scripts allow-same-origin allow-presentation"
                allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share"
                allowfullscreen>
            </iframe>
        </body>
        </html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var currentVideoID: String?
        var onPlayingStateChanged: ((Bool) -> Void)?

        private let allowedHosts = [
            "www.youtube.com",
            "www.youtube-nocookie.com",
            "youtube.com",
            "youtube-nocookie.com",
            "m.youtube.com",
            "i.ytimg.com",
            "s.ytimg.com"
        ]

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "youtubePlayerState",
                  let state = message.body as? Int else { return }
            onPlayingStateChanged?(state == 1 || state == 3)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            if url.scheme == "about" || url.absoluteString.isEmpty {
                decisionHandler(.allow)
                return
            }

            guard url.scheme?.lowercased() == "https" else {
                decisionHandler(.cancel)
                return
            }

            if let host = url.host?.lowercased(),
               allowedHosts.contains(host) || allowedHosts.contains(where: { host.hasSuffix($0) }) {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if let url = navigationResponse.response.url,
               url.scheme?.lowercased() == "https" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }
    }
}

#else

struct YouTubePlayerView: View {
    let videoID: String
    var autoplay: Bool = false
    var startSeconds: Int = 0
    var mute: Bool = false
    var loop: Bool = false
    var controls: Bool = true
    var playsInline: Bool = true
    var onPlayingStateChanged: ((Bool) -> Void)? = nil

    var body: some View {
        Rectangle()
            .fill(Color.black.opacity(0.85))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                    Text("YouTube video unavailable on this platform")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
    }
}

#endif
