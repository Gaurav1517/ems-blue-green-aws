// Seeds an admin login plus sample departments, leave types and employees.
// Safe to run more than once: existing rows are left untouched.
require('dotenv').config();
const { sequelize, Employee, Department, LeaveType } = require('./model');
const { hashPassword } = require('./utils/passwordHelper');

const DEPARTMENTS = ['Engineering', 'Human Resources', 'Finance', 'Sales'];
const LEAVE_TYPES = [['Annual Leave', 20], ['Sick Leave', 10], ['Casual Leave', 7]];
const EMPLOYEES = [
    ['Admin', 'User', 'admin@ems.local', 'admin', 'System Administrator', 'Engineering', 150000],
    ['Priya', 'Sharma', 'hr@ems.local', 'hr', 'HR Manager', 'Human Resources', 90000],
    ['Rahul', 'Verma', 'manager@ems.local', 'manager', 'Engineering Manager', 'Engineering', 120000],
    ['Asha', 'Nair', 'employee@ems.local', 'employee', 'DevOps Engineer', 'Engineering', 80000],
    ['Vikram', 'Singh', 'vikram@ems.local', 'employee', 'Accountant', 'Finance', 60000],
    ['Neha', 'Gupta', 'neha@ems.local', 'employee', 'Sales Executive', 'Sales', 55000],
];
// No default: an empty value (e.g. a mistyped `read -s`) must stop the seed, not fall back to a known password.
const PASSWORD = process.env.SEED_PASSWORD || '';

(async() => {
    if (PASSWORD.length < 10) throw new Error('SEED_PASSWORD is missing or shorter than 10 characters - nothing seeded');
    await sequelize.authenticate();
    await sequelize.sync();

    const depts = {};
    for (const name of DEPARTMENTS) {
        [depts[name]] = await Department.findOrCreate({ where: { name } });
    }
    for (const [name, max_days] of LEAVE_TYPES) {
        await LeaveType.findOrCreate({ where: { name }, defaults: { max_days } });
    }

    const hashed = await hashPassword(PASSWORD);
    for (const [first_name, last_name, email, role, position, dept, basic_salary] of EMPLOYEES) {
        await Employee.findOrCreate({
            where: { email },
            defaults: {
                first_name, last_name, email, role, position, basic_salary,
                password: hashed,
                department_id: depts[dept].id,
                hire_date: new Date(),
                is_password_changed: true,
            },
        });
    }

    console.log(`Seed complete. Log in with admin@ems.local and the SEED_PASSWORD you provided (${EMPLOYEES.length} users).`);
    await sequelize.close();
})().catch((err) => {
    console.error('Seed failed:', err);
    process.exit(1);
});
