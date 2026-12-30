import { renderPrivacyHtml } from "./privacy.ts";

export interface Env {
  ENVIRONMENT?: string;
  ASSETS?: { fetch: typeof fetch };
}

function isNonLiveRequest(url: URL, env: Env): boolean {
  return (
    (env?.ENVIRONMENT !== undefined && env.ENVIRONMENT !== "live") ||
    url.hostname.startsWith("test.") ||
    url.hostname.endsWith(".workers.dev")
  );
}

function isHtmlResponse(res: Response): boolean {
  const contentType = (res.headers.get("Content-Type") || "").toLowerCase();
  return contentType.includes("text/html");
}

async function fetchPrivacyMarkdown(
  requestUrl: string,
  assets: { fetch: typeof fetch }
): Promise<string | null> {
  const assetUrl = new URL("/assets/assets/privacy.md", requestUrl);
  const res = await assets.fetch(new Request(assetUrl));
  if (res.ok && !isHtmlResponse(res)) {
    return await res.text();
  }
  await res.body?.cancel();

  const manifestUrl = new URL("/precache_manifest.json", requestUrl);
  const manifestRes = await assets.fetch(new Request(manifestUrl));
  if (!manifestRes.ok || isHtmlResponse(manifestRes)) {
    await manifestRes.body?.cancel();
    return null;
  }

  const manifest = (await manifestRes.json()) as { entries?: Array<{ url?: string }> };
  const privacyEntry = manifest?.entries?.find(
    (entry) =>
      typeof entry?.url === "string" &&
      /^assets\/assets\/privacy(?:\.[0-9a-f]+)?\.md$/i.test(entry.url)
  );
  if (!privacyEntry?.url) {
    return null;
  }

  const hashedUrl = new URL("/" + privacyEntry.url.replace(/^\/+/, ""), requestUrl);
  const hashedRes = await assets.fetch(new Request(hashedUrl));
  if (hashedRes.ok && !isHtmlResponse(hashedRes)) {
    return await hashedRes.text();
  }
  await hashedRes.body?.cancel();
  return null;
}

export function createWebWorker() {
  let cachedPrivacyMarkdown: string | null = null;

  return {
    async fetch(request: Request, env: Env): Promise<Response> {
      const url = new URL(request.url);
      const nonLive = isNonLiveRequest(url, env);

      if ((request.method === "GET" || request.method === "HEAD") &&
          (url.pathname === "/privacy" || url.pathname === "/privacy/")) {
        let markdown = cachedPrivacyMarkdown;

        if (!markdown && env?.ASSETS) {
          try {
            const loaded = await fetchPrivacyMarkdown(request.url, env.ASSETS);
            if (loaded !== null) {
              markdown = loaded;
              cachedPrivacyMarkdown = markdown;
            }
          } catch (err) {
            console.error("Failed to fetch privacy markdown from ASSETS:", err);
          }
        }

        if (!markdown) {
          return new Response("Privacy policy is temporarily unavailable.", {
            status: 503,
            headers: { "Content-Type": "text/plain; charset=utf-8" },
          });
        }

        const accept = request.headers.get("Accept") || "";
        if (accept.includes("text/markdown") || accept.includes("text/plain")) {
          const headers: Record<string, string> = {
            "Content-Type": accept.includes("text/markdown")
              ? "text/markdown; charset=utf-8"
              : "text/plain; charset=utf-8",
          };
          if (nonLive) {
            headers["X-Robots-Tag"] = "noindex, nofollow";
          }
          return new Response(markdown, {
            status: 200,
            headers,
          });
        }

        const headers: Record<string, string> = {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "public, max-age=0, must-revalidate",
        };
        if (nonLive) {
          headers["X-Robots-Tag"] = "noindex, nofollow";
        }
        return new Response(renderPrivacyHtml(markdown), {
          status: 200,
          headers,
        });
      }

      if ((request.method === "GET" || request.method === "HEAD") &&
          url.pathname === "/robots.txt") {
        if (nonLive) {
          return new Response(
            request.method === "HEAD" ? null : "User-agent: *\nDisallow: /\n",
            {
              status: 200,
              headers: {
                "Content-Type": "text/plain; charset=utf-8",
                "Cache-Control": "public, max-age=0, must-revalidate",
              },
            }
          );
        }
      }

      if ((request.method === "GET" || request.method === "HEAD") &&
          url.pathname === "/llms.txt") {
        if (nonLive && env?.ASSETS) {
          const res = await env.ASSETS.fetch(request);
          const headers = new Headers(res.headers);
          headers.set("X-Robots-Tag", "noindex, nofollow");
          return new Response(request.method === "HEAD" ? null : res.body, {
            status: res.status,
            statusText: res.statusText,
            headers,
          });
        }
      }

      if (url.pathname === "/.well-known" || url.pathname.startsWith("/.well-known/")) {
        const makeWellKnownNotFound = () => {
          const headers: Record<string, string> = {
            "Content-Type": "text/plain; charset=utf-8",
            "Cache-Control": "public, max-age=0, must-revalidate",
          };
          if (nonLive) {
            headers["X-Robots-Tag"] = "noindex, nofollow";
          }
          return new Response(request.method === "HEAD" ? null : "Not Found", {
            status: 404,
            headers,
          });
        };

        if (env?.ASSETS) {
          const res = await env.ASSETS.fetch(request);
          const contentType = (res.headers.get("Content-Type") || "").toLowerCase();
          if (res.status === 404 || (res.status === 200 && contentType.includes("text/html"))) {
            await res.body?.cancel();
            return makeWellKnownNotFound();
          }

          const isAppLinkJson =
            url.pathname === "/.well-known/apple-app-site-association" ||
            url.pathname === "/.well-known/assetlinks.json";

          if (isAppLinkJson || nonLive) {
            const headers = new Headers(res.headers);
            if (isAppLinkJson) {
              headers.set("Content-Type", "application/json; charset=utf-8");
              if (!headers.has("Cache-Control")) {
                headers.set("Cache-Control", "public, max-age=3600");
              }
            }
            if (nonLive) {
              headers.set("X-Robots-Tag", "noindex, nofollow");
            }
            return new Response(request.method === "HEAD" ? null : res.body, {
              status: res.status,
              statusText: res.statusText,
              headers,
            });
          }

          return res;
        }

        return makeWellKnownNotFound();
      }

      if (url.pathname.startsWith("/assets/assets/generated/")) {
        const makeGeneratedNotFound = () => {
          const headers: Record<string, string> = {
            "Content-Type": "text/plain; charset=utf-8",
            "Cache-Control": "public, max-age=0, must-revalidate",
          };
          if (nonLive) {
            headers["X-Robots-Tag"] = "noindex, nofollow";
          }
          return new Response(request.method === "HEAD" ? null : "Not Found", {
            status: 404,
            headers,
          });
        };

        if (
          !nonLive &&
          /^\/assets\/assets\/generated\/unreleasedChangeLog(?:\.[0-9a-f]+)?\.md$/i.test(url.pathname)
        ) {
          return makeGeneratedNotFound();
        }

        if (env?.ASSETS) {
          const res = await env.ASSETS.fetch(request);
          if (res.status === 404 || (res.status === 200 && isHtmlResponse(res))) {
            await res.body?.cancel();
            return makeGeneratedNotFound();
          }
          return res;
        }

        return makeGeneratedNotFound();
      }

      if (env?.ASSETS) {
        return env.ASSETS.fetch(request);
      }

      return new Response("Not Found", { status: 404 });
    },
  };
}

export default createWebWorker();
