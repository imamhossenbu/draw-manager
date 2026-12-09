// Branded Bangla email for verification and reset codes.
// Colours follow the app (black background, turquoise #2DD4BF, Hind Siliguri).
// Only the 6-digit code is interpolated; no user-supplied text goes into the HTML.

export type Purpose = "verify" | "reset";

const COPY: Record<Purpose, { subject: string; title: string; lead: string; ignore: string }> = {
  verify: {
    subject: "ড্র ম্যানেজার: ইমেইল যাচাইয়ের কোড",
    title: "আপনার ইমেইল যাচাই করুন",
    lead: "ড্র ম্যানেজারে এই ইমেইলটি যোগ করতে নিচের কোডটি অ্যাপে লিখুন।",
    ignore: "আপনি এই অনুরোধ না করে থাকলে ইমেইলটি উপেক্ষা করুন।",
  },
  reset: {
    subject: "ড্র ম্যানেজার: পাসওয়ার্ড রিসেটের কোড",
    title: "পাসওয়ার্ড রিসেট করুন",
    lead: "আপনার account-এর পাসওয়ার্ড রিসেটের অনুরোধ এসেছে। নিচের কোডটি অ্যাপে লিখে নতুন পাসওয়ার্ড দিন।",
    ignore: "আপনি অনুরোধ না করে থাকলে ইমেইলটি উপেক্ষা করুন, আপনার পাসওয়ার্ড বদলাবে না।",
  },
};

export function renderCodeEmail(purpose: Purpose, code: string): { subject: string; html: string; text: string } {
  if (!/^\d{6}$/.test(code)) throw new Error("bad code");
  const c = COPY[purpose];
  const font = "'Hind Siliguri', 'Noto Sans Bengali', 'Segoe UI', Arial, sans-serif";
  const html = `<!DOCTYPE html>
<html lang="bn">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark">
<title>${c.subject}</title>
<link href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;600;700&display=swap" rel="stylesheet">
</head>
<body style="margin:0;padding:0;background:#000000;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#000000;">
<tr><td align="center" style="padding:32px 16px;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#111413;border:1px solid #1F2A28;border-radius:20px;">
    <tr><td style="padding:28px 28px 8px 28px;font-family:${font};">
      <div style="display:inline-block;width:36px;height:36px;border-radius:50%;border:6px solid #2DD4BF;box-sizing:border-box;vertical-align:middle;"></div>
      <span style="font-size:20px;font-weight:700;color:#FFFFFF;vertical-align:middle;margin-left:10px;">ড্র ম্যানেজার</span>
    </td></tr>
    <tr><td style="padding:16px 28px 0 28px;font-family:${font};">
      <h1 style="margin:0;font-size:22px;line-height:1.4;font-weight:700;color:#FFFFFF;">${c.title}</h1>
      <p style="margin:10px 0 0 0;font-size:15px;line-height:1.7;color:#B8C4C2;">${c.lead}</p>
    </td></tr>
    <tr><td align="center" style="padding:24px 28px;">
      <div style="background:#0B1F1C;border:1px solid #2DD4BF;border-radius:14px;padding:18px 12px;font-family:'SFMono-Regular',Consolas,'Courier New',monospace;font-size:34px;font-weight:700;letter-spacing:10px;color:#2DD4BF;">${code}</div>
    </td></tr>
    <tr><td style="padding:0 28px 8px 28px;font-family:${font};">
      <p style="margin:0;font-size:14px;line-height:1.7;color:#B8C4C2;">কোডটি <b style="color:#FFFFFF;">১০ মিনিট</b> পর্যন্ত চলবে।</p>
      <p style="margin:6px 0 0 0;font-size:14px;line-height:1.7;color:#B8C4C2;">এই কোড কাউকে বলবেন না। ড্র ম্যানেজার বা আপনার কমিটির ম্যানেজার কখনো এই কোড চাইবে না।</p>
    </td></tr>
    <tr><td style="padding:16px 28px 28px 28px;font-family:${font};border-top:1px solid #1F2A28;">
      <p style="margin:12px 0 0 0;font-size:13px;line-height:1.6;color:#7A8785;">${c.ignore}</p>
    </td></tr>
  </table>
  <p style="margin:16px 0 0 0;font-family:${font};font-size:12px;color:#55605E;">ড্র ম্যানেজার · কমিটির হিসাব আর ড্র</p>
</td></tr>
</table>
</body>
</html>`;
  const text = `${c.title}\n\n${c.lead}\n\nকোড: ${code}\n\nকোডটি ১০ মিনিট পর্যন্ত চলবে। এই কোড কাউকে বলবেন না।\n${c.ignore}\n\nড্র ম্যানেজার`;
  return { subject: c.subject, html, text };
}
