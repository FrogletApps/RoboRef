import { bindings, defineConfig, exports } from "cf/config";

/**
 * Cloudflare Worker configuration for the RoboRef Web PWA and /privacy endpoint.
 * Select an environment with `--mode test` (default) or `--mode live`.
 */
export default defineConfig(({ mode }) => {
  const isLive = mode === "live";

  return {
    worker: {
      name: isLive ? "roboref" : "roboref-test",
      compatibilityDate: "2026-08-24",
      entrypoint: "worker/index.ts",
      workersDev: !isLive,
      observability: {
        enabled: true,
        logs: {
          enabled: true,
        },
      },
      assets: {
        notFoundHandling: "single-page-application",
        runWorkerFirst: [
          "/privacy",
          "/privacy/",
          "/robots.txt",
          "/llms.txt",
          "/.well-known/*",
          "/assets/assets/generated/unreleasedChangeLog.md",
        ],
      },
      domains: [isLive ? "roboref.app" : "test.roboref.app"],
      env: {
        ENVIRONMENT: bindings.text(isLive ? "live" : "test"),
        ASSETS: bindings.assets(),
      },
      // Cleanup legacy Durable Object class from previous stack
      exports: {
        ShareInstance: exports.durableObject({
          state: "deleted",
        }),
      },
    },
  };
});
