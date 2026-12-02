'use strict';

/** Classifica um código HTTP do jeito que o módulo 6 ensina: de quem é o problema? */
function classificar(codigo) {
  if (!Number.isInteger(codigo) || codigo < 100 || codigo > 599) {
    throw new RangeError(`código HTTP inválido: ${codigo}`);
  }
  if (codigo < 300) return 'sucesso';
  if (codigo < 400) return 'redirecionamento';
  if (codigo < 500) return 'erro do cliente';
  return 'erro do servidor';
}

module.exports = { classificar };
