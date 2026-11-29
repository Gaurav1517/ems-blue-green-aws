const { Sequelize } = require('sequelize');

const sequelize = new Sequelize(
    process.env.DB_NAME,
    process.env.DB_USER,
    process.env.DB_PASSWORD, {
        host: process.env.DB_HOST,
        port: process.env.DB_PORT || 3306,
        dialect: 'mysql',
        logging: false,
        // DB_SSL=true: encrypt the connection and verify the server certificate against the
        // Amazon RDS CA bundle shipped with mysql2 (aws-ssl-profiles)
        dialectOptions: process.env.DB_SSL === 'true' ? { ssl: 'Amazon RDS' } : {},
    }
);

module.exports = sequelize;