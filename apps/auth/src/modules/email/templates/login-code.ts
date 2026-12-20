/** Table layout and inline styles keep the message usable in email clients. */
export function renderLoginCodeEmail(code: string): { html: string; text: string } {
    const safeCode = code.replace(/[&<>"']/g, (character) => ({
        "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
    })[character]!);

    return {
        text: `Your Evi sign-in code: ${code}\n\nThis code expires in 5 minutes. Enter it in the app to continue.\n\nIf you didn't request this code, you can ignore this email. Don't share your code with anyone.`,
        html: `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Your Evi sign-in code</title>
<style>@media screen and (max-width:480px){.page{padding:24px 16px!important}.content{padding:32px 24px!important}.title{font-size:36px!important;line-height:40px!important}.code{font-size:36px!important;letter-spacing:6px!important}}</style>
</head>
<body style="margin:0;padding:0;background:#f3f2ef;color:#252523;font-family:Arial,Helvetica,sans-serif;-webkit-text-size-adjust:100%;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;mso-hide:all;">Enter your code to sign in to Evi. It expires in 5 minutes.</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f3f2ef;">
<tr><td class="page" align="center" style="padding:48px 24px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:512px;">
<tr><td style="padding:0 0 24px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr>
<td style="font-size:28px;line-height:32px;font-weight:600;letter-spacing:-1px;">Evi</td>
<td align="right" style="font-size:12px;line-height:20px;color:#686863;">Your personal assistant</td>
</tr></table>
</td></tr>
<tr><td class="content" style="background:#fffefa;padding:40px;border-top:2px solid #252523;">
<table role="presentation" cellpadding="0" cellspacing="0" aria-hidden="true"><tr><td style="background:#252523;color:#fffefa;border-radius:12px 12px 12px 0;padding:8px 12px;font-family:Georgia,serif;font-size:20px;line-height:20px;">e.</td></tr></table>
<h1 class="title" style="margin:32px 0 16px;font-family:Georgia,'Times New Roman',serif;font-size:44px;line-height:48px;font-weight:400;letter-spacing:-1px;">Your next<br>conversation starts here</h1>
<p style="margin:0 0 32px;font-size:16px;line-height:24px;color:#686863;">Use this code to sign in to Evi.</p>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td style="border-top:1px solid #deded7;border-bottom:1px solid #deded7;padding:24px 0;">
<p style="margin:0 0 12px;font-size:12px;line-height:20px;color:#686863;">Your sign-in code</p>
<p class="code" style="margin:0;font-family:'Courier New',monospace;font-size:44px;line-height:52px;font-weight:400;letter-spacing:8px;font-variant-numeric:tabular-nums;color:#252523;">${safeCode}</p>
<p style="margin:12px 0 0;font-size:12px;line-height:20px;color:#686863;">Expires in 5 minutes</p>
</td></tr></table>
<p style="margin:24px 0 0;font-size:12px;line-height:20px;color:#686863;">Keep this code private. If you didn’t request it, you can ignore this email.</p>
</td></tr>
<tr><td style="padding:24px 0 0;font-size:12px;line-height:20px;color:#686863;">Sent for your sign-in to Evi</td></tr>
</table>
</td></tr></table>
</body>
</html>`,
    };
}
