package com.gdav.bible.bible_references.service;

import com.gdav.bible.bible_references.model.Keyword;
import com.gdav.bible.bible_references.model.SearchResponse;
import com.gdav.bible.bible_references.model.SearchResultResponse;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.MountableFile;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * La búsqueda contra una PostgreSQL real: su consulta nativa usa {@code f_unaccent} y
 * {@code ~*}, que H2 no entiende, así que ninguna otra prueba la ejecuta.
 *
 * <p>La base se inicializa con los scripts de {@code docs/sql} que se aplican a mano en
 * producción, de modo que un cambio que los rompa también falla aquí.
 *
 * <p>Sin Docker en marcha la clase se omite, no falla.
 */
@Testcontainers(disabledWithoutDocker = true)
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
@DisplayName("Búsqueda contra PostgreSQL")
class BibleSearchPostgresTest {

    private static final String INIT = "/docker-entrypoint-initdb.d/";

    /** Misma versión mayor que RDS (17.9). */
    @Container
    static final PostgreSQLContainer POSTGRES = new PostgreSQLContainer("postgres:17-alpine")
            .withUrlParam("currentSchema", "bible_schema")
            .withCopyFileToContainer(MountableFile.forClasspathResource("postgres/01-esquema.sql"), INIT + "01.sql")
            .withCopyFileToContainer(MountableFile.forHostPath("docs/sql/01-funcion.sql"), INIT + "02.sql")
            .withCopyFileToContainer(MountableFile.forHostPath("docs/sql/02-indice.sql"), INIT + "03.sql");

    @DynamicPropertySource
    static void datasource(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", POSTGRES::getJdbcUrl);
        registry.add("spring.datasource.username", POSTGRES::getUsername);
        registry.add("spring.datasource.password", POSTGRES::getPassword);
    }

    @Autowired
    private IBibleService bibleService;

    @Test
    @DisplayName("ignora acentos y mayúsculas en los dos sentidos")
    void ignoraAcentosYMayusculas() {
        assertThat(bibleService.search("espiritu", null).verses())
                .extracting(SearchResponse::verseNumber).containsExactly(2);
        assertThat(bibleService.search("LÚZ", null).verses())
                .extracting(SearchResponse::verseNumber).containsExactly(3);
    }

    @Test
    @DisplayName("solo encuentra el término al principio de una palabra")
    void soloInicioDePalabra() {
        assertThat(bibleService.search("cielo", null).verses()).hasSize(1);
        assertThat(bibleService.search("ielos", null).verses()).isEmpty();
    }

    @Test
    @DisplayName("el límite cuenta versículos, y cada uno sale con todas sus palabras en orden")
    void elLimiteNoParteVersiculos() {
        SearchResultResponse resultado = bibleService.search("Dios", 1);

        assertThat(resultado.truncated()).isTrue();
        assertThat(resultado.verses()).singleElement().satisfies(versiculo ->
                assertThat(versiculo.keywords()).extracting(Keyword::strongNumber)
                        .containsExactly("H7225", "H1254", "H430"));
    }

    @Test
    @DisplayName("no mezcla otras ediciones de la Biblia")
    void soloEdicionPorDefecto() {
        SearchResultResponse resultado = bibleService.search("Dios", null);

        assertThat(resultado.truncated()).isFalse();
        assertThat(resultado.verses()).hasSize(3);
    }
}
