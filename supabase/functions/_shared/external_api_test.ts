import { Buffer } from "node:buffer";
import {
  authHeaders,
  executeExternalRequest,
  executeExternalResource,
  ExternalApiError,
  fetchOpenApiDocument,
  isPublicIpv4,
  mergeCredentials,
  resourceUrl,
  safeBaseUrl,
  sendExternalApiRequest,
} from "./external_api.ts";

function assert(value: unknown, message = "assertion failed"): asserts value {
  if (!value) throw new Error(message);
}
async function rejects(fn: () => unknown | Promise<unknown>) {
  try {
    await fn();
  } catch {
    return;
  }
  throw new Error("expected rejection");
}

Deno.test("URLs and paths reject SSRF and origin changes", async () => {
  for (
    const url of [
      "http://example.com",
      "https://127.0.0.1",
      "https://user:pass@example.com",
      "https://localhost",
      "https://example.com:8443",
      "https://example.com?q=x",
    ]
  ) {
    await rejects(() => safeBaseUrl(url));
  }
  for (
    const path of [
      "//evil.com",
      "/\\evil",
      "/%2e%2e/secret",
      "/x?token=bad",
      "/%252e%252e/x",
    ]
  ) {
    await rejects(() => resourceUrl("https://example.com/api", path, {}));
  }
  assert(
    resourceUrl("https://example.com/api", "/users", { q: "a b" }).href ===
      "https://example.com/api/users?q=a+b",
  );
  await rejects(() => resourceUrl("https://example.com", "/x", { x: {} }));
  for (
    const ip of [
      "10.0.0.1",
      "169.254.169.254",
      "127.0.0.1",
      "100.64.1.1",
      "192.168.1.1",
      "224.1.1.1",
    ]
  ) assert(!isPublicIpv4(ip));
  assert(isPublicIpv4("8.8.8.8"));
});

Deno.test("credentials validated and redacted, result retains upstream status", async () => {
  await rejects(() =>
    authHeaders("api_key", { header_name: "Host", header_value: "secret" })
  );
  const integration = {
    base_url: "https://example.com",
    auth_type: "bearer_token",
    auth_config: { token: "secret" },
    enabled: true,
  };
  const result = await executeExternalRequest(
    integration,
    { path: "/x", http_method: "POST" },
    {},
    { a: 1 },
    "run:1",
    async (_url, method, headers, body) => {
      assert(
        method === "POST" && headers.authorization === "Bearer secret" &&
          body === '{"a":1}',
      );
      assert(headers["idempotency-key"] === "run:1");
      return { status: 422, text: '{"message":"secret","ok":false}' };
    },
  );
  assert(
    !result.ok && result.status_code === 422 &&
      JSON.stringify(result.body).includes("[REDACTED]"),
  );
  const filtered = await executeExternalRequest(
    integration,
    { path: "/x", http_method: "GET" },
    { status: "active", limit: 5 },
    { ignored: true },
    undefined,
    async (url, method, headers, body) => {
      assert(method === "GET" && body === undefined);
      assert(headers["content-type"] === undefined);
      assert(url.searchParams.get("status") === "active");
      assert(url.searchParams.get("limit") === "5");
      return { status: 200, text: '{"items":[]}' };
    },
  );
  assert(filtered.ok && filtered.status_code === 200);
});

Deno.test("editing preserves credentials only for the same origin and authentication type", async () => {
  const existing = {
    base_url: "https://example.com/api",
    auth_type: "api_key",
    auth_config: { header_name: "X-Key", header_value: "secret" },
  };
  const base = "https://EXAMPLE.com:443/other";
  const saved = mergeCredentials(
    "api_key",
    {
      header_name: "",
      header_value: "",
    },
    base,
    existing,
  );
  assert(saved.header_name === "X-Key" && saved.header_value === "secret");
  assert(
    Object.keys(mergeCredentials("none", {}, base, existing)).length === 0,
  );
  await rejects(() =>
    mergeCredentials("bearer_token", { token: "" }, base, existing)
  );
  await rejects(() =>
    mergeCredentials("api_key", { token: "secret" }, base, existing)
  );
  await rejects(() =>
    executeExternalRequest(
      {
        base_url: "https://example.com",
        auth_type: "none",
        auth_config: {},
        enabled: true,
      },
      { path: "/x", http_method: "POST" },
      {},
      { n: NaN },
    )
  );
});

Deno.test("changing origin discards old credentials until complete replacements are supplied", async () => {
  const base = "https://new.example.com/api";
  for (
    const [type, oldConfig, replacement] of [
      ["api_key", { header_name: "X-Key", header_value: "old" }, {
        header_name: "X-New",
        header_value: "new",
      }],
      ["bearer_token", { token: "old" }, { token: "new" }],
      ["basic", { username: "old-user", password: "old" }, {
        username: "new-user",
        password: "new",
      }],
    ] as const
  ) {
    for (
      const oldBase of [
        "https://old.example.com",
        "http://new.example.com",
        "https://new.example.com:8443",
        "not a URL",
      ]
    ) {
      const existing = {
        base_url: oldBase,
        auth_type: type,
        auth_config: oldConfig,
      };
      const cleared = mergeCredentials(type, {}, base, existing);
      assert(Object.keys(cleared).length === 0);
      const blank = { ...existing, base_url: base, auth_config: cleared };
      assert(Object.keys(mergeCredentials(type, {}, base, blank)).length === 0);
      const saved = mergeCredentials(type, replacement, base, existing);
      assert(JSON.stringify(saved) === JSON.stringify(replacement));
      const restored = mergeCredentials(type, replacement, base, blank);
      assert(JSON.stringify(restored) === JSON.stringify(replacement));
      const integration = {
        base_url: base,
        auth_type: type,
        auth_config: cleared,
        enabled: true,
      };
      let sent = false;
      try {
        await executeExternalRequest(
          integration,
          { path: "/", http_method: "GET" },
          undefined,
          undefined,
          undefined,
          async () => {
            sent = true;
            return { status: 200, text: "{}" };
          },
        );
        throw new Error("expected missing-credentials failure");
      } catch (error) {
        assert(
          error instanceof ExternalApiError && error.outcome === "not_sent",
        );
      }
      assert(!sent, "connection test must not send without new credentials");
    }
  }
  const old = {
    base_url: "https://old.example.com",
    auth_type: "api_key",
    auth_config: { header_name: "X-Key", header_value: "old" },
  };
  await rejects(() =>
    mergeCredentials("api_key", { header_name: "X-New" }, base, old)
  );
  await rejects(() => mergeCredentials("api_key", {}, base));
  await rejects(() =>
    mergeCredentials("api_key", {}, "http://new.example.com", old)
  );
  await rejects(() =>
    mergeCredentials("api_key", {}, "https://new.example.com:8443", old)
  );
});

Deno.test("manual and bot resource execution stop before sending with cleared credentials", async () => {
  const db = {
    from(table: string) {
      const builder = {
        select: (_: string) => builder,
        eq: (_: string, __: string) => builder,
        maybeSingle: () =>
          Promise.resolve({
            data: table === "tenant_api_resources"
              ? {
                integration_id: "integration",
                enabled: true,
                http_method: "GET",
                path: "/",
                enabled_for_automation: true,
                allow_automation_writes: false,
              }
              : {
                base_url: "https://new.example.com",
                auth_type: "bearer_token",
                auth_config: {},
                enabled: true,
              },
            error: null,
          }),
      };
      return builder;
    },
  };
  for (const automation of [false, true]) {
    try {
      await executeExternalResource(db, {
        tenantId: "tenant",
        resourceId: "resource",
        automation,
      });
      throw new Error("expected missing-credentials failure");
    } catch (error) {
      assert(error instanceof ExternalApiError && error.outcome === "not_sent");
      assert(error.message === "Credenciales incompletas o inválidas");
    }
  }
});

Deno.test("all write methods return HTTP rejection but propagate ambiguous failures without retry", async () => {
  const integration = {
    base_url: "https://example.com",
    auth_type: "none",
    auth_config: {},
    enabled: true,
  };
  for (const method of ["POST", "PUT", "PATCH", "DELETE"]) {
    const resource = { path: "/orders", http_method: method };
    for (const status of [400, 422, 500, 503]) {
      const result = await executeExternalRequest(
        integration,
        resource,
        {},
        { id: 1 },
        undefined,
        async () => ({ status, text: '{"error":"rejected"}' }),
      );
      assert(result.ok === false && result.status_code === status);
      assert(JSON.stringify(result.body) === '{"error":"rejected"}');
    }
    for (const status of [502, 504]) {
      let attempts = 0;
      const expected = new ExternalApiError(
        "Fallo externo sanitizado",
        status,
        "unknown",
      );
      try {
        await executeExternalRequest(
          integration,
          resource,
          {},
          { id: 1 },
          undefined,
          async () => {
            attempts++;
            throw expected;
          },
        );
        throw new Error("expected exception");
      } catch (error) {
        assert(
          error instanceof ExternalApiError && error === expected &&
            error.outcome === "unknown",
        );
      }
      assert(attempts === 1, "mutations must never be retried");
    }
  }
});

Deno.test("outbound transport pins checked DNS, blocks redirects and limits response", async () => {
  let requests = 0;
  let closed = 0;
  const encoder = new TextEncoder();
  let response = encoder.encode(
    "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}",
  );
  let written: Uint8Array[] = [];
  const dependencies = {
    resolve: async () => [{ address: "8.8.8.8", family: 4 }],
    timeoutMs: 100,
    connect: async (address: string, hostname: string) => {
      requests++;
      assert(address === "8.8.8.8", "TCP must connect to the checked IP");
      assert(
        hostname === "example.com",
        "TLS must verify the original hostname",
      );
      let offset = 0;
      written = [];
      return {
        write: async (data: Uint8Array) => {
          const count = Math.min(7, data.length);
          written.push(data.slice(0, count));
          return count;
        },
        read: async (buffer: Uint8Array) => {
          if (offset === response.length) return null;
          const count = Math.min(buffer.length, response.length - offset);
          buffer.set(response.subarray(offset, offset + count));
          offset += count;
          return count;
        },
        close: () => {
          closed++;
        },
      };
    },
  };
  const url = new URL("https://example.com");
  const result = await sendExternalApiRequest(
    url,
    "POST",
    { "content-type": "application/json" },
    '"é"',
    dependencies,
  );
  assert(result.status === 200 && result.text === "{}");
  const request = Buffer.concat(written).toString("utf8");
  assert(request.startsWith("POST / HTTP/1.1\r\n"));
  assert(request.includes("\r\nhost: example.com\r\n"));
  assert(request.includes("\r\ncontent-length: 4\r\n"));
  assert(request.endsWith('\r\n\r\n"é"'));
  for (const status of [301, 302, 303, 307, 308]) {
    response = encoder.encode(
      `HTTP/1.1 ${status} Redirect\r\nLocation: https://other.example\r\nContent-Length: 0\r\n\r\n`,
    );
    const before = requests;
    try {
      await sendExternalApiRequest(
        url,
        "GET",
        { authorization: "Bearer secret" },
        undefined,
        dependencies,
      );
      throw new Error("expected redirect rejection");
    } catch (error) {
      assert(
        error instanceof ExternalApiError && error.outcome === "responded",
      );
    }
    assert(
      requests === before + 1,
      "redirect must not trigger another request",
    );
  }
  response = encoder.encode(
    "HTTP/1.1 200 OK\r\nContent-Length: 262145\r\n\r\n" + "x".repeat(262145),
  );
  await rejects(() =>
    sendExternalApiRequest(url, "GET", {}, undefined, dependencies)
  );
  dependencies.resolve = async () => [{
    address: "127.0.0.1",
    family: 4,
  }];
  await rejects(() =>
    sendExternalApiRequest(url, "GET", {}, undefined, dependencies)
  );
  assert(
    Number(requests) === 7,
    "private DNS must be rejected before connecting",
  );
  dependencies.timeoutMs = 1;
  dependencies.resolve = async () => {
    await new Promise((resolve) => setTimeout(resolve, 10));
    return [{ address: "8.8.8.8", family: 4 }];
  };
  await rejects(() =>
    sendExternalApiRequest(url, "GET", {}, undefined, dependencies)
  );
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert(
    Number(requests) === 7,
    "timed out DNS must never send a late request",
  );
  assert(
    closed === 7,
    "all opened connections must be closed, including failed requests",
  );
});

Deno.test("outbound transport reads chunked, fragmented and EOF responses and rejects truncation", async () => {
  const encoder = new TextEncoder();
  let response =
    "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\n{}\r\n0\r\n\r\n";
  const dependencies = {
    resolve: async () => [{ address: "8.8.8.8", family: 4 }],
    timeoutMs: 1000,
    connect: async () => {
      const bytes = encoder.encode(response);
      let offset = 0;
      return {
        write: async (data: Uint8Array) => data.length,
        read: async (buffer: Uint8Array) => {
          if (offset === bytes.length) return null;
          const count = Math.min(3, bytes.length - offset);
          buffer.set(bytes.subarray(offset, offset + count));
          offset += count;
          return count;
        },
        close: () => {},
      };
    },
  };
  const send = () =>
    sendExternalApiRequest(
      new URL("https://example.com"),
      "GET",
      {},
      undefined,
      dependencies,
    );
  assert((await send()).text === "{}");
  response =
    "HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}";
  assert((await send()).text === "{}");
  response = "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n" + "x".repeat(17000);
  assert((await send()).text === "x".repeat(17000));
  response = "HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\n{}";
  await rejects(send);
  response = "HTTP/1.1 200 OK\r\nX-Large: " + "x".repeat(33 * 1024) +
    "\r\n\r\n";
  await rejects(send);
});

Deno.test("outbound connection failures preserve uncertain outcomes without retry or late writes", async () => {
  for (const phase of ["connect", "write", "read"]) {
    let attempts = 0;
    let closed = 0;
    const dependencies = {
      resolve: async () => [{ address: "8.8.8.8", family: 4 }],
      timeoutMs: 100,
      connect: async () => {
        attempts++;
        if (phase === "connect") throw new Error("private diagnostic detail");
        return {
          write: async (bytes: Uint8Array) => {
            if (phase === "write") throw new Error("private diagnostic detail");
            return bytes.length;
          },
          read: async (): Promise<number | null> => {
            throw new Error("private diagnostic detail");
          },
          close: () => {
            closed++;
          },
        };
      },
    };
    try {
      await sendExternalApiRequest(
        new URL("https://example.com"),
        "POST",
        {},
        "{}",
        dependencies,
      );
      throw new Error("expected failure");
    } catch (error) {
      assert(error instanceof ExternalApiError);
      assert(error.outcome === (phase === "connect" ? "not_sent" : "unknown"));
      assert(!error.message.includes("private diagnostic"));
    }
    assert(attempts === 1);
    assert(closed === (phase === "connect" ? 0 : 1));
  }
  let writes = 0;
  let closed = 0;
  const dependencies = {
    resolve: async () => [{ address: "8.8.8.8", family: 4 }],
    timeoutMs: 1,
    connect: async () => {
      await new Promise((resolve) => setTimeout(resolve, 10));
      return {
        write: async (data: Uint8Array) => {
          writes++;
          return data.length;
        },
        read: async () => null,
        close: () => {
          closed++;
        },
      };
    },
  };
  await rejects(() =>
    sendExternalApiRequest(
      new URL("https://example.com"),
      "POST",
      {},
      "{}",
      dependencies,
    )
  );
  await new Promise((resolve) => setTimeout(resolve, 20));
  assert(writes === 0 && closed === 1);
});

Deno.test("automation requires resource enablement and explicit write opt-in, scoped by tenant", async () => {
  const calls: string[] = [];
  let resource: Record<string, unknown> | null = {
    integration_id: "integration",
    enabled: true,
    http_method: "POST",
    path: "/x",
    enabled_for_automation: false,
    allow_automation_writes: false,
  };
  const db = {
    from(table: string) {
      calls.push(table);
      const builder = {
        select: (_: string) => builder,
        eq: (key: string, value: string) => {
          calls.push(`${key}:${value}`);
          return builder;
        },
        maybeSingle: () =>
          Promise.resolve({
            data: table === "tenant_api_resources" ? resource : null,
            error: null,
          }),
      };
      return builder;
    },
  };
  const input = {
    tenantId: "tenant-a",
    resourceId: "resource",
    automation: true,
  };
  await rejects(() => executeExternalResource(db, input));
  assert(
    !calls.includes("tenant_api_integrations") &&
      calls.includes("tenant_id:tenant-a"),
  );
  resource.enabled_for_automation = true;
  await rejects(() => executeExternalResource(db, input));
  assert(!calls.includes("tenant_api_integrations"));
  resource.allow_automation_writes = true;
  await rejects(() => executeExternalResource(db, input));
  assert(calls.includes("tenant_api_integrations"));
  calls.length = 0;
  resource.http_method = "GET";
  resource.allow_automation_writes = false;
  await rejects(() => executeExternalResource(db, input));
  assert(
    calls.includes("tenant_api_integrations"),
    "GET does not require the write opt-in",
  );
  resource = null;
  await rejects(() =>
    executeExternalResource(db, { ...input, tenantId: "tenant-b" })
  );
});

Deno.test("OpenAPI documentation downloads publicly, without credentials and without redirects", async () => {
  for (const url of ["", "http://example.com/doc.json", "https://127.0.0.1/doc", "https://user:p@example.com/doc", "https://localhost/doc", "https://example.com:8443/doc"]) {
    await rejects(() => fetchOpenApiDocument(url, () => Promise.resolve({ status: 200, text: "{}" })));
  }
  let seen: { url: string; method: string; headers: Record<string, string> } | undefined;
  const text = await fetchOpenApiDocument("https://docs.example.com/openapi.yaml?v=2#x", (url, method, headers) => {
    seen = { url: url.href, method, headers };
    return Promise.resolve({ status: 200, text: "openapi: 3.0.0" });
  });
  assert(text === "openapi: 3.0.0");
  assert(seen?.url === "https://docs.example.com/openapi.yaml?v=2" && seen.method === "GET");
  assert(!Object.keys(seen.headers).some((key) => /authorization|api-key|cookie/i.test(key)));
  for (const response of [{ status: 404, text: "x" }, { status: 200, text: " " }]) {
    await rejects(() => fetchOpenApiDocument("https://docs.example.com/x", () => Promise.resolve(response)));
  }
  try {
    await fetchOpenApiDocument("https://docs.example.com/x", () => {
      throw new ExternalApiError("Respuesta externa demasiado grande", 502, "responded");
    });
    throw new Error("expected rejection");
  } catch (error) {
    assert(error instanceof ExternalApiError && /256 KB/.test(error.message));
  }
});
