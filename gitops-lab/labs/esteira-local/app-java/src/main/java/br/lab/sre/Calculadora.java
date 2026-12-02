package br.lab.sre;

/** Regras simples para exercitar build, testes e análise de qualidade. */
public final class Calculadora {

    private Calculadora() {
    }

    public static int soma(int a, int b) {
        return a + b;
    }

    /** Percentual de disponibilidade (SLI): requisições com sucesso sobre o total. */
    public static double disponibilidade(long sucesso, long total) {
        if (total <= 0) {
            throw new IllegalArgumentException("total deve ser maior que zero");
        }
        return 100.0 * sucesso / total;
    }

    public static void main(String[] args) {
        System.out.printf("Disponibilidade: %.3f%%%n", disponibilidade(99_950, 100_000));
    }
}
