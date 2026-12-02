package br.lab.sre;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import org.junit.jupiter.api.Test;

class CalculadoraTest {

    @Test
    void somaDoisNumeros() {
        assertEquals(5, Calculadora.soma(2, 3));
    }

    @Test
    void calculaDisponibilidade() {
        assertEquals(99.95, Calculadora.disponibilidade(99_950, 100_000), 0.0001);
    }

    @Test
    void recusaTotalZero() {
        assertThrows(IllegalArgumentException.class, () -> Calculadora.disponibilidade(0, 0));
    }
}
