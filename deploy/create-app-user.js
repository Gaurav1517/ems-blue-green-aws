// One-time setup, run on a backend EC2 instance through Session Manager.
// Creates the least-privilege MySQL user described by the ems-lab/app-db secret,
// connecting as the RDS master user. The master password is read from MASTER_PW (typed, never stored).
// Usage: MASTER_PW=... node create-app-user.js
const { execFileSync } = require('child_process');
const mysql = require('/opt/ems/backend/node_modules/mysql2/promise');

const app = JSON.parse(execFileSync('aws', ['secretsmanager', 'get-secret-value', '--secret-id', 'ems-lab/app-db',
    '--region', 'ap-south-1', '--query', 'SecretString', '--output', 'text']));

(async() => {
    const db = await mysql.createConnection({
        host: app.DB_HOST, port: Number(app.DB_PORT), user: 'emsadmin', password: process.env.MASTER_PW,
    });
    // '10.0.%' = only clients inside ems-lab-vpc
    await db.query("CREATE USER IF NOT EXISTS ?@'10.0.%' IDENTIFIED BY ?", [app.DB_USER, app.DB_PASSWORD]);
    await db.query(`GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES ON \`${app.DB_NAME}\`.* TO ?@'10.0.%'`, [app.DB_USER]);
    const [rows] = await db.query("SHOW GRANTS FOR ?@'10.0.%'", [app.DB_USER]);
    rows.forEach((r) => console.log(Object.values(r)[0]));
    await db.end();
})().catch((err) => {
    console.error('FAILED:', err.message);
    process.exit(1);
});
