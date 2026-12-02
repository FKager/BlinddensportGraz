package it.a11y.blindensport.webui.ui;

import com.vaadin.flow.component.html.Main;
import com.vaadin.flow.router.RouterLayout;

/**
 * Frame of the signed-out pages: puts the page into a {@code <main>}
 * landmark, so screen-reader users can jump straight to it (axe
 * landmark-one-main / region). Signed-in pages get theirs from
 * {@link MainLayout}.
 */
public class PublicLayout extends Main implements RouterLayout {
    public PublicLayout() {
        setSizeFull();
    }
}
