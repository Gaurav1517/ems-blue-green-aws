// Sets one new password for all seeded @ems.local users (run on a backend instance via Session Manager).
// Usage (from /opt/ems/backend): NEW_PW=... node /opt/ems/launch.js /tmp/reset-seed-passwords.js
const { Op } = require('/opt/ems/backend/node_modules/sequelize');
const { Employee, sequelize } = require('/opt/ems/backend/model');
const { hashPassword } = require('/opt/ems/backend/utils/passwordHelper');

(async() => {
    const pw = process.env.NEW_PW || '';
    if (pw.length < 10) throw new Error('NEW_PW is empty or shorter than 10 characters - nothing changed');
    const [count] = await Employee.update(
        { password: await hashPassword(pw) },
        { where: { email: { [Op.like]: '%@ems.local' } } },
    );
    console.log(`Updated password for ${count} seeded users`);
    await sequelize.close();
})().catch((err) => {
    console.error('FAILED:', err.message);
    process.exit(1);
});
