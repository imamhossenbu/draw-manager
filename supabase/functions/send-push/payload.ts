// Builds the FCM `data` map for a notifications row. Pure (no Deno APIs) so node --test can run it.
//
// FCM rejects a message whose payload is over 4096 bytes and Bangla is 3 bytes a character, so a
// broadcast (title + up to 1000 chars of body, already shown in the `notification` part) never
// copies its text into `data`: the app opens the notifications list and reads the row from there.

export type PushRow = {
  id: string;
  committee_id: string | null;
  kind: string;
  data: Record<string, unknown> | null;
};

export function pushData(r: PushRow): Record<string, string> {
  const base = {
    notification_id: r.id,
    kind: r.kind,
    committee_id: r.committee_id ?? "",
  };
  if (r.kind === "broadcast") return base;
  return {
    ...Object.fromEntries(Object.entries(r.data ?? {}).map(([k, v]) => [k, String(v)])),
    ...base,
  };
}
