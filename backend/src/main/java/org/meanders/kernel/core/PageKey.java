// REQ: REQ-02-031
// REQ: REQ-09-014
// REQ: REQ-25-006
package org.meanders.kernel.core;

import java.util.Objects;

/** Composite page identity (Part 2, Gap 246 / ADR-0097). */
public record PageKey(
        SiteId siteId, ContentType contentType,
        long xenforoId, int pageNumber) {
    public PageKey {
        Objects.requireNonNull(siteId, "siteId");
        Objects.requireNonNull(contentType, "contentType");
        if (xenforoId < 1L || pageNumber < 1) {
            throw new IllegalArgumentException("id and page must be >= 1");
        }
    }
    public static PageKey firstPage(SiteId s, ContentType t, long id) {
        return new PageKey(s, t, id, 1);
    }
}
