const nodemailer = require('nodemailer');

// Transport selection (first match wins):
//   1. SMTP_HOST set      -> generic SMTP, e.g. Amazon SES (values come from the ems-lab/smtp secret on AWS)
//   2. EMAIL_USER + pass  -> Gmail (original upstream behaviour, local use)
//   3. nothing configured -> print to the log instead of failing with "Missing credentials"
const hasSmtp = Boolean(process.env.SMTP_HOST);
const hasGmail = process.env.EMAIL_USER && process.env.EMAIL_APP_PASSWORD;

// Sender used by emailService; SES only accepts a verified address/domain here.
const FROM = process.env.EMAIL_FROM || process.env.EMAIL_USER;

// In production the body is NOT printed, because it can contain temporary passwords and reset links.
const htmlToText = (html = '') => html
    .replace(/<a [^>]*href="([^"]*)"[^>]*>(.*?)<\/a>/gi, '$2: $1')
    .replace(/<[^>]+>/g, '')
    .replace(/\n\s*\n+/g, '\n')
    .trim();

const consoleTransporter = {
    sendMail: async({ to, subject, html }) => {
        if (process.env.NODE_ENV === 'production') {
            console.warn(`[email] not sent (no email configured): "${subject}" to ${to}`);
        } else {
            console.log(`\n========== [DEV EMAIL - not actually sent] ==========\nTo: ${to}\nSubject: ${subject}\n\n${htmlToText(html)}\n=====================================================\n`);
        }
        return { messageId: 'console' };
    },
};

let transporter;
if (hasSmtp) {
    const port = Number(process.env.SMTP_PORT || 587);
    transporter = nodemailer.createTransport({
        host: process.env.SMTP_HOST,
        port,
        secure: port === 465, // 465 = TLS from the start; 587 = STARTTLS upgrade
        requireTLS: port !== 465, // never send credentials over an unencrypted connection
        auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASSWORD },
    });
    console.log(`[email] SMTP transport ${process.env.SMTP_HOST}:${port}, from ${FROM}`);
} else if (hasGmail) {
    transporter = nodemailer.createTransport({
        service: 'gmail',
        auth: { user: process.env.EMAIL_USER, pass: process.env.EMAIL_APP_PASSWORD },
    });
} else {
    transporter = consoleTransporter;
    console.log('[email] no SMTP_HOST or EMAIL_USER/EMAIL_APP_PASSWORD - emails will be printed to this log');
}

transporter.FROM = FROM;
module.exports = transporter;
