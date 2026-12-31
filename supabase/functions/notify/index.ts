// Sends what is waiting in ledger.notice through Firebase (TD-06). The app calls it after a shared change.
// It takes nothing from the caller and returns nothing about anyone. Only random IDs are sent, with a fixed sentence
// that may name who added a record waiting for confirmation, or who accepted or rejected one. Never an amount or a note.
// Secrets: FCM_SERVICE_ACCOUNT (the Firebase sending key, entered by the owner). The SUPABASE_ ones are provided.

const b64 = (b: ArrayBuffer | Uint8Array | string) =>
  btoa(typeof b === "string" ? b : String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function accessToken(account: { client_email: string; private_key: string }) {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = b64(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." + b64(JSON.stringify({
    iss: account.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 600,
  }));
  const der = Uint8Array.from(atob(account.private_key.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const answer = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${unsigned}.${b64(signature)}` }),
  });
  if (!answer.ok) throw new Error(`token ${answer.status}`);
  return (await answer.json()).access_token as string;
}

async function rpc(name: string, body: unknown) {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const answer = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json", "Content-Profile": "api" },
    body: JSON.stringify(body),
  });
  if (!answer.ok) throw new Error(`${name} ${answer.status}`);
  return answer.status === 204 ? null : answer.json();
}

Deno.serve(async () => {
  try {
    // The key is read before anything is taken, so a missing key loses nothing.
    const account = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "");
    const token = await accessToken(account);
    const waiting: { id: string; token: string; scope: string; kind: string; name: string | null; reminder?: boolean; answer?: string | null; answered_by?: string | null }[] = await rpc("take_notices", {});
    for (const notice of waiting) {
      const answer = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token: notice.token,
            notification: {
              title: "Samvahi",
              body: notice.name
                ? notice.reminder
                  ? `${notice.name} is waiting for you to confirm a record.`
                  : `${notice.name} added a record. Waiting for your confirmation.`
                : notice.answered_by
                ? `${notice.answered_by} ${notice.answer === "approve" ? "accepted" : "rejected"} your record request.`
                : "Something new in a shared account or group.",
            },
            // Random IDs only: which shared account or group to open. The tag makes a repeat replace the last one (FR-52).
            data: { id: notice.id, scope: notice.scope, kind: notice.kind },
            // PRIVATE: a phone set to hide sensitive content shows the name only after it is unlocked.
            android: { notification: { tag: notice.scope, visibility: "PRIVATE" } },
          },
        }),
      });
      // 404 means the phone no longer has that address.
      if (answer.status === 404) await rpc("drop_push_token", { p_token: notice.token });
      else if (!answer.ok) console.error(`send ${answer.status}`);
    }
    return new Response(null, { status: 204 });
  } catch (error) {
    // The message names the step only; it never holds the key, a token or a person.
    console.error(error instanceof SyntaxError ? "no usable sending key" : String((error as Error).message));
    return new Response(null, { status: 500 });
  }
});
