'use strict';

const test = require('node:test');
const assert = require('node:assert');
const { classificar } = require('../status');

test('2xx é sucesso', () => assert.strictEqual(classificar(200), 'sucesso'));
test('3xx é redirecionamento', () => assert.strictEqual(classificar(301), 'redirecionamento'));
test('4xx é erro do cliente', () => assert.strictEqual(classificar(404), 'erro do cliente'));
test('5xx é erro do servidor', () => assert.strictEqual(classificar(503), 'erro do servidor'));
test('código inválido gera erro', () => assert.throws(() => classificar(42), RangeError));
