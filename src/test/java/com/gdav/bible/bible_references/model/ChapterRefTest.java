package com.gdav.bible.bible_references.model;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatNullPointerException;

/**
 * Reglas de caché de capítulos, probadas sin Spring ni base de datos: antes vivían en
 * {@code config.VerseCacheCondition} y en expresiones SpEL, y solo se probaban levantando
 * un contexto.
 */
@DisplayName("ChapterRef — edición, clave y cacheabilidad")
class ChapterRefTest {

    @Test
    @DisplayName("includeLXX nulo y falso son la misma edición y la misma clave")
    void nuloYFalsoCompartenClave() {
        assertThat(ChapterRef.of(1, 1, null, null)).isEqualTo(ChapterRef.of(1, 1, null, false));
        assertThat(ChapterRef.of(1, 1, null, null).cacheKey()).isEqualTo("1_1_1_null");
        assertThat(ChapterRef.of(1, 1, null, true).cacheKey()).isEqualTo("2_1_1_null");
    }

    @ParameterizedTest(name = "libro {0}, capítulo {1}")
    @CsvSource({"1,1", "1,2", "1,3", "1,15", "2,3", "40,1", "43,1", "43,3", "66,1"})
    @DisplayName("los nueve capítulos populares se cachean")
    void capitulosPopularesSeCachean(int idBook, int chapter) {
        assertThat(ChapterRef.of(idBook, chapter, null, false).isCacheable()).isTrue();
    }

    @Test
    @DisplayName("ni otro capítulo, ni un versículo suelto, ni la LXX se cachean")
    void restoNoSeCachea() {
        assertThat(ChapterRef.of(1, 7, null, false).isCacheable()).isFalse();
        assertThat(ChapterRef.of(1, 1, 1, false).isCacheable()).isFalse();
        assertThat(ChapterRef.of(1, 1, null, true).isCacheable()).isFalse();
    }

    @Test
    void laEdicionEsObligatoria() {
        assertThatNullPointerException().isThrownBy(() -> new ChapterRef(null, 1, 1, null));
    }
}
