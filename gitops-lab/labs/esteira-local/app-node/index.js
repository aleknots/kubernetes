'use strict';

const http = require('node:http');
const { classificar } = require('./status');

const porta = Number(process.env.PORT || 3000);

const servidor = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  if (url.pathname === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({ status: 'OK' }));
  }
  if (url.pathname === '/classificar') {
    try {
      const codigo = Number(url.searchParams.get('codigo'));
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end(JSON.stringify({ codigo, tipo: classificar(codigo) }));
    } catch (erro) {
      res.writeHead(400, { 'Content-Type': 'application/json' });
      return res.end(JSON.stringify({ erro: erro.message }));
    }
  }
  res.writeHead(404, { 'Content-Type': 'application/json' });
  return res.end(JSON.stringify({ erro: 'não encontrado' }));
});

if (require.main === module) {
  servidor.listen(porta, () => console.log(`status-api ouvindo na porta ${porta}`));
}

module.exports = { servidor };
