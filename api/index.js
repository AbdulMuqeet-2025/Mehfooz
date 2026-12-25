const { createHandler } = require('../server');

const handler = createHandler(undefined, { requireSupabase: true });

module.exports = (req, res) => handler(req, res);
