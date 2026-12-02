package it.a11y.blindensport.webui.mcp;

import tools.jackson.databind.ObjectMapper;
import io.quarkiverse.mcp.server.ToolCallException;
import io.quarkus.vertx.http.runtime.CurrentVertxRequest;
import it.a11y.blindensport.webui.supabase.DbErrorMessages;
import it.a11y.blindensport.webui.supabase.SupabaseException;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.jboss.logging.Logger;
import tools.jackson.core.JacksonException;

/** The one way into an MCP tool: the signed-in user, German errors, and a log line that holds no data. */
@ApplicationScoped
public class McpToolRunner {
    private static final Logger LOG = Logger.getLogger(McpToolRunner.class);

    @Inject
    CurrentVertxRequest request;

    @Inject
    ObjectMapper json;

    String run(String tool, McpToolSupport.Action action) {
        McpUser user = request.getCurrent() == null ? null : request.getCurrent().get(McpAuthFilter.USER);
        if (user == null) {
            throw new ToolCallException("Nicht angemeldet.");
        }
        LOG.infof("MCP %s by %s", tool, user.id());
        try {
            return json.writeValueAsString(action.run(user));
        } catch (SupabaseException e) {
            LOG.infof("MCP %s refused by the database: %s", tool, e.getMessage());
            throw new ToolCallException(DbErrorMessages.german(e));
        } catch (IllegalArgumentException e) {
            throw new ToolCallException(e.getMessage());
        } catch (JacksonException e) {
            throw new IllegalStateException(e);
        }
    }
}
