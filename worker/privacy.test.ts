import { describe, it } from "node:test";
import assert from "node:assert";
import { createWebWorker } from "./index.ts";

describe("RoboRef Web Worker (/privacy & Static Assets)", () => {
  it("serves responsive HTML from Cloudflare ASSETS binding", async () => {
    const worker = createWebWorker();
    const mockMarkdown = "# RoboRef Privacy Policy\n\n- No tracking\n";

    const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          const reqUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          assert.match(reqUrl, /\/assets\/assets\/privacy\.md$/);
          return new Response(mockMarkdown, { status: 200 });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/html/);
    const html = await res.text();
    assert.match(html, /RoboRef Privacy Policy/);
    assert.match(html, /<li>No tracking<\/li>/);
  });

  it("serves raw markdown when requested via Accept header", async () => {
    const worker = createWebWorker();
    const mockMarkdown = "# RoboRef Privacy Policy\n\nRaw content";

    const res = await worker.fetch(
      new Request("https://roboref.app/privacy/", {
        headers: { Accept: "text/markdown" },
      }),
      {
        ASSETS: {
          fetch: async () => new Response(mockMarkdown, { status: 200 }),
        },
      }
    );

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/markdown/);
    assert.strictEqual(await res.text(), mockMarkdown);
  });

  it("returns 503 when ASSETS fails to load privacy.md", async () => {
    const worker = createWebWorker();
    const originalError = console.error;
    console.error = () => {};

    try {
      const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
        ASSETS: {
          fetch: async () => {
            throw new Error("ASSETS unavailable");
          },
        },
      });

      assert.strictEqual(res.status, 503);
      assert.strictEqual(await res.text(), "Privacy policy is temporarily unavailable.");
    } finally {
      console.error = originalError;
    }
  });

  it("delegates non-privacy routes to ASSETS", async () => {
    const worker = createWebWorker();
    let forwardedUrl = "";

    const res = await worker.fetch(new Request("https://roboref.app/manifest.json"), {
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          forwardedUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          return new Response('{"name":"RoboRef"}', { status: 200 });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(forwardedUrl, "https://roboref.app/manifest.json");
  });

  it("delegates live /robots.txt requests to ASSETS", async () => {
    const worker = createWebWorker();
    const staticRobots = "User-agent: *\nAllow: /\n";
    let forwardedUrl = "";

    const res = await worker.fetch(new Request("https://roboref.app/robots.txt"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          forwardedUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          return new Response(staticRobots, {
            status: 200,
            headers: { "Content-Type": "text/plain; charset=utf-8" },
          });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(forwardedUrl, "https://roboref.app/robots.txt");
    assert.strictEqual(await res.text(), staticRobots);
  });

  it("disallows indexing on test environment without calling ASSETS", async () => {
    const worker = createWebWorker();
    let assetsCalled = false;

    const res = await worker.fetch(new Request("https://test.roboref.app/robots.txt"), {
      ENVIRONMENT: "test",
      ASSETS: {
        fetch: async () => {
          assetsCalled = true;
          return new Response("User-agent: *\nAllow: /\n", { status: 200 });
        },
      },
    });

    assert.strictEqual(assetsCalled, false);
    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/plain/);
    assert.strictEqual(await res.text(), "User-agent: *\nDisallow: /\n");
  });

  it("disallows indexing on workers.dev hosts even without ENVIRONMENT set", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(
      new Request("https://roboref-test.example.workers.dev/robots.txt"),
      {}
    );

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/plain/);
    assert.strictEqual(await res.text(), "User-agent: *\nDisallow: /\n");
  });

  it("returns empty body for HEAD /robots.txt on test environment", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(
      new Request("https://test.roboref.app/robots.txt", { method: "HEAD" }),
      { ENVIRONMENT: "test" }
    );

    assert.strictEqual(res.status, 200);
    assert.match(res.headers.get("Content-Type") || "", /text\/plain/);
    assert.strictEqual(await res.text(), "");
  });

  it("includes canonical and Open Graph metadata without X-Robots-Tag on live /privacy", async () => {
    const worker = createWebWorker();
    const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async () => new Response("# Privacy Policy", { status: 200 }),
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), null);
    const html = await res.text();
    assert.match(html, /<link rel="canonical" href="https:\/\/roboref\.app\/privacy">/);
    assert.match(html, /<meta property="og:title" content="RoboRef Privacy Policy">/);
  });

  it("sets X-Robots-Tag noindex, nofollow on non-live /privacy", async () => {
    const worker = createWebWorker();
    const res = await worker.fetch(new Request("https://test.roboref.app/privacy"), {
      ENVIRONMENT: "test",
      ASSETS: {
        fetch: async () => new Response("# Privacy Policy", { status: 200 }),
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), "noindex, nofollow");
  });

  it("delegates live /llms.txt requests to ASSETS without X-Robots-Tag", async () => {
    const worker = createWebWorker();
    const llmsTxt = "# RoboRef\n\n> Summary\n";
    let forwardedUrl = "";

    const res = await worker.fetch(new Request("https://roboref.app/llms.txt"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          forwardedUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          return new Response(llmsTxt, {
            status: 200,
            headers: { "Content-Type": "text/plain; charset=utf-8" },
          });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(forwardedUrl, "https://roboref.app/llms.txt");
    assert.strictEqual(res.headers.get("X-Robots-Tag"), null);
    assert.strictEqual(await res.text(), llmsTxt);
  });

  it("sets X-Robots-Tag noindex, nofollow on test /llms.txt", async () => {
    const worker = createWebWorker();
    const llmsTxt = "# RoboRef\n\n> Summary\n";

    const res = await worker.fetch(new Request("https://test.roboref.app/llms.txt"), {
      ENVIRONMENT: "test",
      ASSETS: {
        fetch: async () =>
          new Response(llmsTxt, {
            status: 200,
            headers: { "Content-Type": "text/plain; charset=utf-8" },
          }),
      },
    });

    assert.strictEqual(res.status, 200);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), "noindex, nofollow");
    assert.strictEqual(await res.text(), llmsTxt);
  });

  it("returns empty body and X-Robots-Tag on HEAD /llms.txt for workers.dev", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(
      new Request("https://roboref-test.example.workers.dev/llms.txt", { method: "HEAD" }),
      {
        ASSETS: {
          fetch: async () =>
            new Response("# RoboRef\n", {
              status: 200,
              headers: { "Content-Type": "text/plain; charset=utf-8" },
            }),
        },
      }
    );

    assert.strictEqual(res.status, 200);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), "noindex, nofollow");
    assert.strictEqual(await res.text(), "");
  });

  it("returns 404 instead of SPA HTML fallback for /.well-known/ard.json", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(new Request("https://roboref.app/.well-known/ard.json"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async () =>
          new Response("<!DOCTYPE html><html></html>", {
            status: 200,
            headers: { "Content-Type": "text/html; charset=utf-8" },
          }),
      },
    });

    assert.strictEqual(res.status, 404);
    assert.match(res.headers.get("Content-Type") || "", /text\/plain/);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), null);
    assert.strictEqual(await res.text(), "Not Found");
  });

  it("returns 404 instead of SPA HTML fallback for /.well-known/ai-catalog.json", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(new Request("https://roboref.app/.well-known/ai-catalog.json"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async () =>
          new Response("<!DOCTYPE html><html></html>", {
            status: 200,
            headers: { "Content-Type": "text/html" },
          }),
      },
    });

    assert.strictEqual(res.status, 404);
    assert.match(res.headers.get("Content-Type") || "", /text\/plain/);
    assert.strictEqual(await res.text(), "Not Found");
  });

  it("returns 404 with empty body and X-Robots-Tag on HEAD /.well-known/ard.json on test", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(
      new Request("https://test.roboref.app/.well-known/ard.json", { method: "HEAD" }),
      {
        ENVIRONMENT: "test",
        ASSETS: {
          fetch: async () =>
            new Response(null, {
              status: 200,
              headers: { "Content-Type": "text/html" },
            }),
        },
      }
    );

    assert.strictEqual(res.status, 404);
    assert.strictEqual(res.headers.get("X-Robots-Tag"), "noindex, nofollow");
    assert.strictEqual(await res.text(), "");
  });

  it("passes through real non-HTML assets under /.well-known/ and tags non-live hosts", async () => {
    const worker = createWebWorker();
    const manifestJson = JSON.stringify({ entries: [] });

    const liveRes = await worker.fetch(new Request("https://roboref.app/.well-known/ard.json"), {
      ENVIRONMENT: "live",
      ASSETS: {
        fetch: async () =>
          new Response(manifestJson, {
            status: 200,
            headers: { "Content-Type": "application/json; charset=utf-8" },
          }),
      },
    });

    assert.strictEqual(liveRes.status, 200);
    assert.strictEqual(liveRes.headers.get("X-Robots-Tag"), null);
    assert.strictEqual(await liveRes.text(), manifestJson);

    const testRes = await worker.fetch(new Request("https://test.roboref.app/.well-known/ard.json"), {
      ENVIRONMENT: "test",
      ASSETS: {
        fetch: async () =>
          new Response(manifestJson, {
            status: 200,
            headers: { "Content-Type": "application/json; charset=utf-8" },
          }),
      },
    });

    assert.strictEqual(testRes.status, 200);
    assert.strictEqual(testRes.headers.get("X-Robots-Tag"), "noindex, nofollow");
    assert.strictEqual(await testRes.text(), manifestJson);
  });

  it("blocks unhashed and hashed unreleasedChangeLog.md on live without calling ASSETS", async () => {
    const worker = createWebWorker();
    let assetsCalled = false;
    const mockAssets = {
      fetch: async () => {
        assetsCalled = true;
        return new Response("- **Draft**: Leaked.\n", { status: 200 });
      },
    };

    const paths = [
      "/assets/assets/generated/unreleasedChangeLog.md",
      "/assets/assets/generated/unreleasedChangeLog.deadbeef.md",
    ];

    for (const pathname of paths) {
      for (const env of [{ ENVIRONMENT: "live", ASSETS: mockAssets }, { ASSETS: mockAssets }]) {
        for (const method of ["GET", "HEAD"] as const) {
          const res = await worker.fetch(
            new Request(`https://roboref.app${pathname}`, {
              method,
            }),
            env
          );
          assert.strictEqual(res.status, 404);
          assert.strictEqual(assetsCalled, false);
          assert.strictEqual(await res.text(), method === "HEAD" ? "" : "Not Found");
        }
      }
    }
  });

  it("delegates unhashed and hashed unreleasedChangeLog.md to ASSETS on test environment", async () => {
    const worker = createWebWorker();
    const content = "- **Draft**: Visible on test.\n";

    for (const pathname of [
      "/assets/assets/generated/unreleasedChangeLog.md",
      "/assets/assets/generated/unreleasedChangeLog.deadbeef.md",
    ]) {
      let assetsCalled = false;

      const res = await worker.fetch(
        new Request(`https://test.roboref.app${pathname}`),
        {
          ENVIRONMENT: "test",
          ASSETS: {
            fetch: async () => {
              assetsCalled = true;
              return new Response(content, { status: 200 });
            },
          },
        }
      );

      assert.strictEqual(assetsCalled, true);
      assert.strictEqual(res.status, 200);
      assert.strictEqual(await res.text(), content);
    }
  });

  it("loads hashed privacy markdown via precache_manifest.json when unhashed path returns SPA HTML", async () => {
    const worker = createWebWorker();
    const mockMarkdown = "# RoboRef Privacy Policy\n\nHashed content\n";
    const requestedUrls: string[] = [];

    const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          const reqUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          requestedUrls.push(new URL(reqUrl).pathname);
          if (reqUrl.endsWith("/assets/assets/privacy.md")) {
            return new Response("<!DOCTYPE html><html></html>", {
              status: 200,
              headers: { "Content-Type": "text/html; charset=utf-8" },
            });
          }
          if (reqUrl.endsWith("/precache_manifest.json")) {
            return new Response(
              JSON.stringify({
                version: 1,
                entries: [
                  { url: "assets/assets/privacy.deadbeef.md", hash: "deadbeef", size: 42, urlHashed: true },
                ],
              }),
              {
                status: 200,
                headers: { "Content-Type": "application/json" },
              }
            );
          }
          if (reqUrl.endsWith("/assets/assets/privacy.deadbeef.md")) {
            return new Response(mockMarkdown, {
              status: 200,
              headers: { "Content-Type": "text/markdown; charset=utf-8" },
            });
          }
          return new Response("Not Found", { status: 404 });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    const html = await res.text();
    assert.match(html, /Hashed content/);
    assert.deepStrictEqual(requestedUrls, [
      "/assets/assets/privacy.md",
      "/precache_manifest.json",
      "/assets/assets/privacy.deadbeef.md",
    ]);
  });

  it("loads hashed privacy markdown via precache_manifest.json when unhashed path returns 404", async () => {
    const worker = createWebWorker();
    const mockMarkdown = "# RoboRef Privacy Policy\n\nFallback after 404\n";

    const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
      ASSETS: {
        fetch: async (input: RequestInfo | URL) => {
          const reqUrl = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
          if (reqUrl.endsWith("/assets/assets/privacy.md")) {
            return new Response("Not Found", { status: 404 });
          }
          if (reqUrl.endsWith("/precache_manifest.json")) {
            return new Response(
              JSON.stringify({
                version: 1,
                entries: [
                  { url: "assets/assets/privacy.1234abcd.md", hash: "1234abcd", size: 42, urlHashed: true },
                ],
              }),
              {
                status: 200,
                headers: { "Content-Type": "application/json" },
              }
            );
          }
          if (reqUrl.endsWith("/assets/assets/privacy.1234abcd.md")) {
            return new Response(mockMarkdown, {
              status: 200,
              headers: { "Content-Type": "text/markdown; charset=utf-8" },
            });
          }
          return new Response("Not Found", { status: 404 });
        },
      },
    });

    assert.strictEqual(res.status, 200);
    const html = await res.text();
    assert.match(html, /Fallback after 404/);
  });

  it("returns 503 instead of HTML when both privacy.md and precache_manifest.json return SPA HTML", async () => {
    const worker = createWebWorker();

    const res = await worker.fetch(new Request("https://roboref.app/privacy"), {
      ASSETS: {
        fetch: async () =>
          new Response("<!DOCTYPE html><html></html>", {
            status: 200,
            headers: { "Content-Type": "text/html; charset=utf-8" },
          }),
      },
    });

    assert.strictEqual(res.status, 503);
    assert.strictEqual(await res.text(), "Privacy policy is temporarily unavailable.");
  });
});
