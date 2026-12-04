import assert from "node:assert/strict";
import { sendPasswordRecovery } from "./password_recovery.ts";

Deno.test("password recovery sends email to the selected user and surfaces failures", async () => {
  const sent: { email: string; redirectTo: string }[] = [];
  let failure: Error | null = null;
  let email: string | undefined = "user@example.test";
  const auth = {
    admin: {
      getUserById: (id: string) => {
        assert.equal(id, "target");
        return Promise.resolve({ data: { user: { email } }, error: null });
      },
    },
    resetPasswordForEmail: (
      address: string,
      options: { redirectTo: string },
    ) => {
      sent.push({ email: address, redirectTo: options.redirectTo });
      return Promise.resolve({ error: failure });
    },
  };
  await sendPasswordRecovery(auth, "target", "https://example.test");
  assert.deepEqual(sent, [{
    email: "user@example.test",
    redirectTo: "https://example.test",
  }]);
  failure = new Error("email service failed");
  await assert.rejects(
    sendPasswordRecovery(auth, "target", "https://example.test"),
    /email service failed/,
  );
  email = undefined;
  await assert.rejects(
    sendPasswordRecovery(auth, "target", "https://example.test"),
    /User email not found/,
  );
  assert.equal(sent.length, 2);
});
