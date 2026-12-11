package com.gdav.bible.bible_references.service;

import com.gdav.bible.bible_references.config.CacheConfig;
import com.gdav.bible.bible_references.model.ChapterRef;
import com.gdav.bible.bible_references.model.StrongCode;
import com.gdav.bible.bible_references.repository.CompoundWordRepository;
import com.gdav.bible.bible_references.repository.SearchRepository;
import com.gdav.bible.bible_references.repository.SourceWordRepository;
import com.gdav.bible.bible_references.repository.VerseRepository;
import com.gdav.bible.bible_references.repository.entity.SourceWordEntity;
import com.gdav.bible.bible_references.repository.entity.VerseEntity;
import com.gdav.bible.bible_references.repository.entity.VerseId;
import org.junit.jupiter.api.Test;
import org.springframework.boot.autoconfigure.AutoConfigurations;
import org.springframework.boot.cache.autoconfigure.CacheAutoConfiguration;
import org.springframework.boot.test.context.ConfigDataApplicationContextInitializer;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.cache.CacheManager;
import org.springframework.cache.annotation.EnableCaching;
import org.springframework.cache.caffeine.CaffeineCache;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Comprueba la caché de la capa de servicio <b>a través de los proxies reales de Spring</b>.
 *
 * <p>Hace falta porque las expresiones SpEL de {@code @Cacheable} —la clave y la condición—
 * no se compilan: se evalúan al invocar el método. {@code BibleServiceTest} y
 * {@code StrongServiceTest} construyen el servicio con Mockito y no pasan por la
 * infraestructura de caché, así que una errata en {@code #idBook} o en el nombre del bean de
 * condición pasaría la suite entera y fallaría en la primera petición de producción.
 *
 * <p>Se lee el {@code application.yaml} real, de modo que si un nombre de caché deja de estar
 * declarado en {@code spring.cache.cache-names} estas pruebas fallan.
 */
class ServiceCachingTest {

    @Configuration(proxyBeanMethods = false)
    @EnableCaching(order = Ordered.HIGHEST_PRECEDENCE)
    static class Contexto {

        @Bean VerseRepository verseRepository() { return mock(VerseRepository.class); }
        @Bean SearchRepository searchRepository() { return mock(SearchRepository.class); }
        @Bean SourceWordRepository sourceWordRepository() { return mock(SourceWordRepository.class); }
        @Bean CompoundWordRepository compoundWordRepository() { return mock(CompoundWordRepository.class); }


        @Bean IBibleService bibleService(VerseRepository v, SearchRepository s) {
            return new BibleService(v, s);
        }

        @Bean IStrongService strongService(SourceWordRepository s, CompoundWordRepository c) {
            return new StrongService(s, c);
        }
    }

    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withInitializer(new ConfigDataApplicationContextInitializer())
            .withUserConfiguration(Contexto.class, CacheConfig.class)
            .withConfiguration(AutoConfigurations.of(CacheAutoConfiguration.class));

    /** Génesis 1 está en la lista de ChapterRef: la segunda llamada no toca el repositorio. */
    @Test
    void capituloDeLaListaSeCacheaTrasLaPrimeraLlamada() {
        runner.run(context -> {
            VerseRepository repo = context.getBean(VerseRepository.class);
            when(repo.findAllByIdBookAndChapter(eq(1), eq(1), eq(1), any())).thenReturn(List.of(versiculo()));

            IBibleService servicio = context.getBean(IBibleService.class);
            var primera = servicio.getChapter(ChapterRef.of(1, 1, null, false));
            var segunda = servicio.getChapter(ChapterRef.of(1, 1, null, false));

            assertThat(segunda).isSameAs(primera);
            verify(repo, times(1)).findAllByIdBookAndChapter(eq(1), eq(1), eq(1), any());
        });
    }

    /** El capítulo 7 de Génesis no está en la lista: la condición debe dejarlo fuera. */
    @Test
    void capituloFueraDeLaListaNoSeCachea() {
        runner.run(context -> {
            VerseRepository repo = context.getBean(VerseRepository.class);
            when(repo.findAllByIdBookAndChapter(eq(1), eq(1), eq(7), any())).thenReturn(List.of(versiculo()));

            IBibleService servicio = context.getBean(IBibleService.class);
            servicio.getChapter(ChapterRef.of(1, 7, null, false));
            servicio.getChapter(ChapterRef.of(1, 7, null, false));

            verify(repo, times(2)).findAllByIdBookAndChapter(eq(1), eq(1), eq(7), any());
        });
    }

    /** La misma biblia pedida como null y como false no debe ocupar dos entradas. */
    @Test
    void includeLxxNuloYFalsoCompartenEntrada() {
        runner.run(context -> {
            VerseRepository repo = context.getBean(VerseRepository.class);
            when(repo.findAllByIdBookAndChapter(eq(1), eq(1), eq(1), any())).thenReturn(List.of(versiculo()));

            IBibleService servicio = context.getBean(IBibleService.class);
            servicio.getChapter(ChapterRef.of(1, 1, null, null));
            servicio.getChapter(ChapterRef.of(1, 1, null, false));

            verify(repo, times(1)).findAllByIdBookAndChapter(eq(1), eq(1), eq(1), any());
        });
    }

    /**
     * Regresión del defecto que arrastraba la caché de repositorio: su clave omitía
     * {@code translatedWord}, así que dos peticiones del mismo código Strong con distinta
     * palabra traducida colisionaban y la segunda recibía la respuesta de la primera.
     */
    @Test
    void detalleDistingueLasPeticionesPorTranslatedWord() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), eq("Dios"), anyList(), any()))
                    .thenReturn(palabra("H430", "dios"));
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), eq("jueces"), anyList(), any()))
                    .thenReturn(palabra("H430", "jueces"));

            IStrongService servicio = context.getBean(IStrongService.class);
            var conDios = servicio.getStrongDetail(StrongCode.of("H430"), null, "Dios", null);
            var conJueces = servicio.getStrongDetail(StrongCode.of("H430"), null, "jueces", null);

            assertThat(conDios.meaning()).isEqualTo("dios");
            assertThat(conJueces.meaning()).isEqualTo("jueces");
        });
    }

    /** El mismo código con y sin {@code idBook} no debe compartir entrada de caché. */
    @Test
    void detalleDistingueLasPeticionesPorIdBook() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), any(), anyList(), isNull()))
                    .thenReturn(palabra("H430", "todos"));
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), any(), anyList(), eq(1)))
                    .thenReturn(palabra("H430", "genesis"));

            IStrongService servicio = context.getBean(IStrongService.class);
            var sinLibro = servicio.getStrongDetail(StrongCode.of("H430"), null, null, null);
            var conLibro = servicio.getStrongDetail(StrongCode.of("H430"), null, null, 1);

            assertThat(sinLibro.meaning()).isEqualTo("todos");
            assertThat(conLibro.meaning()).isEqualTo("genesis");
        });
    }

    /**
     * Regresión de la clave concatenada con {@code '_'} (corregida el 2026-12-02): como las
     * palabras son texto libre, {@code ("a_b", "c")} y {@code ("a", "b_c")} producían la misma
     * cadena {@code H430_a_b_c_null} y la segunda petición recibía la respuesta de la primera.
     */
    @Test
    void detalleNoConfundePalabrasQueContienenElSeparador() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), eq("a_b"), eq("c"), anyList(), any()))
                    .thenReturn(palabra("H430", "primera"));
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), eq("a"), eq("b_c"), anyList(), any()))
                    .thenReturn(palabra("H430", "segunda"));

            IStrongService servicio = context.getBean(IStrongService.class);
            var primera = servicio.getStrongDetail(StrongCode.of("H430"), "a_b", "c", null);
            var segunda = servicio.getStrongDetail(StrongCode.of("H430"), "a", "b_c", null);

            assertThat(primera.meaning()).isEqualTo("primera");
            assertThat(segunda.meaning()).isEqualTo("segunda");
        });
    }

    /** Un parámetro ausente y la palabra literal {@code "null"} tampoco deben compartir entrada. */
    @Test
    void detalleNoConfundeParametroNuloConLaPalabraNull() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), isNull(), anyList(), any()))
                    .thenReturn(palabra("H430", "sin filtro"));
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), any(), eq("null"), anyList(), any()))
                    .thenReturn(palabra("H430", "literal"));

            IStrongService servicio = context.getBean(IStrongService.class);
            var sinFiltro = servicio.getStrongDetail(StrongCode.of("H430"), null, null, null);
            var literal = servicio.getStrongDetail(StrongCode.of("H430"), null, "null", null);

            assertThat(sinFiltro.meaning()).isEqualTo("sin filtro");
            assertThat(literal.meaning()).isEqualTo("literal");
        });
    }

    /** La clave nueva sigue acertando: la misma petición, con otra grafía del código, no repite la consulta. */
    @Test
    void detalleSeCacheaParaLaMismaPeticion() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findByIdWordAndTransliteratedWordWithVerses(eq("H430"), eq("elohim"), eq("Dios"), anyList(), eq(1)))
                    .thenReturn(palabra("H430", "dios"));

            IStrongService servicio = context.getBean(IStrongService.class);
            var primera = servicio.getStrongDetail(StrongCode.of("H430"), "elohim", "Dios", 1);
            var segunda = servicio.getStrongDetail(StrongCode.of("h430"), "elohim", "Dios", 1);

            assertThat(segunda).isSameAs(primera);
            verify(repo, times(1)).findByIdWordAndTransliteratedWordWithVerses(eq("H430"), eq("elohim"), eq("Dios"), anyList(), eq(1));
        });
    }

    /**
     * H430 es popular: la segunda petición, aunque llegue con otra grafía, sale de la caché
     * {@code strongStats} y no repite ninguna de las consultas del método.
     */
    @Test
    void estadisticasDeCodigoPopularSeCacheanTrasLaPrimeraLlamada() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findById("H430")).thenReturn(Optional.of(palabra("H430", "dios")));

            IStrongService servicio = context.getBean(IStrongService.class);
            var primera = servicio.getStrongKeywordsGrouped(StrongCode.of("H430"));
            var segunda = servicio.getStrongKeywordsGrouped(StrongCode.of("h430"));

            assertThat(segunda).isSameAs(primera);
            verify(repo, times(1)).findById("H430");
            verify(repo, times(1)).findKeywordCountsByIdWord(eq("H430"), anyList());
        });
    }

    /** H7225 no es popular: la condición debe dejarlo fuera de la caché. */
    @Test
    void estadisticasDeCodigoNoPopularNoSeCachean() {
        runner.run(context -> {
            SourceWordRepository repo = context.getBean(SourceWordRepository.class);
            when(repo.findById("H7225")).thenReturn(Optional.of(palabra("H7225", "principio")));

            IStrongService servicio = context.getBean(IStrongService.class);
            servicio.getStrongKeywordsGrouped(StrongCode.of("H7225"));
            servicio.getStrongKeywordsGrouped(StrongCode.of("H7225"));

            verify(repo, times(2)).findById("H7225");
        });
    }

    /**
     * {@code strongDetails} lleva su propio tope, más bajo que el común: sus respuestas pesan
     * hasta ~0,7 MB y la condición solo filtra por código, no por las palabras de la petición.
     * Las otras dos cachés conservan el {@code spec} común de {@code application.yaml}.
     */
    @Test
    void strongDetailsTieneTopePropioYLasDemasElComun() {
        runner.run(context -> {
            CacheManager cm = context.getBean(CacheManager.class);

            assertThat(maximo(cm, "strongDetails")).isEqualTo(50);
            assertThat(maximo(cm, "chapters")).isEqualTo(500);
            assertThat(maximo(cm, "strongStats")).isEqualTo(500);
        });
    }

    private static long maximo(CacheManager cm, String nombre) {
        CaffeineCache cache = (CaffeineCache) cm.getCache(nombre);
        assertThat(cache).as("caché %s declarada", nombre).isNotNull();
        return cache.getNativeCache().policy().eviction().orElseThrow().getMaximum();
    }

    private static VerseEntity versiculo() {
        VerseEntity v = new VerseEntity();
        v.setId(new VerseId(1, 1, 1, 1));
        v.setText("En el principio creó Dios los cielos y la tierra.");
        return v;
    }

    private static SourceWordEntity palabra(String idWord, String meaning) {
        SourceWordEntity e = new SourceWordEntity();
        e.setIdWord(idWord);
        e.setMeaning(meaning);
        return e;
    }
}
