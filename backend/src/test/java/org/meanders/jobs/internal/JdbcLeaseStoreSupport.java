// REQ: REQ-26-005
// REQ: REQ-26-006
package org.meanders.jobs.internal;

import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import javax.sql.DataSource;

/** Scripted failing DataSources for store tests. */
final class JdbcLeaseStoreSupport {

    private JdbcLeaseStoreSupport() {
    }

    static DataSource connectionThrowing(
            SQLException failure) {
        return (DataSource) Proxy.newProxyInstance(
                loader(), new Class<?>[] {DataSource.class},
                (proxy, method, args) -> {
                    throw failure;
                });
    }

    static DataSource nullConnection() {
        return (DataSource) Proxy.newProxyInstance(
                loader(), new Class<?>[] {DataSource.class},
                (proxy, method, args) -> null);
    }

    static DataSource prepareThrowing(SQLException failure) {
        Connection conn = (Connection) Proxy.newProxyInstance(
                loader(), new Class<?>[] {Connection.class},
                (proxy, method, args) -> {
                    if (method.getReturnType()
                            .equals(Void.TYPE)) {
                        return null;
                    }
                    throw failure;
                });
        return singleConnection(conn);
    }

    static DataSource queryThrowing(SQLException failure) {
        PreparedStatement stmt = (PreparedStatement)
                Proxy.newProxyInstance(loader(),
                        new Class<?>[] {
                                PreparedStatement.class},
                        failingQuery(failure));
        return singleConnection(connectionFor(stmt));
    }

    static DataSource rowsThrowing(SQLException failure,
            Instant now) {
        ResultSet rows = rowsProxy(failure, now,
                true, false);
        PreparedStatement stmt = (PreparedStatement)
                Proxy.newProxyInstance(loader(),
                        new Class<?>[] {
                                PreparedStatement.class},
                        returningQuery(rows));
        return singleConnection(connectionFor(stmt));
    }

    static DataSource closeThrowing(SQLException failure,
            Instant now) {
        ResultSet rows = rowsProxy(failure, now,
                false, true);
        PreparedStatement stmt = (PreparedStatement)
                Proxy.newProxyInstance(loader(),
                        new Class<?>[] {
                                PreparedStatement.class},
                        returningQuery(rows));
        return singleConnection(connectionFor(stmt));
    }

    static DataSource stmtCloseThrowing(SQLException failure,
            Instant now) {
        ResultSet rows = rowsProxy(failure, now,
                false, false);
        PreparedStatement stmt = throwingCloser(failure,
                rows);
        return singleConnection(connectionFor(stmt));
    }

    private static ResultSet rowsProxy(SQLException failure,
            Instant now, boolean failNext,
            boolean failClose) {
        return (ResultSet) Proxy.newProxyInstance(
                loader(), new Class<?>[] {ResultSet.class},
                (proxy, method, args) -> {
                    if (method.getName().equals("close")) {
                        if (failClose) {
                            throw failure;
                        }
                        return null;
                    }
                    if (method.getReturnType()
                            .equals(Void.TYPE)) {
                        return null;
                    }
                    if (method.getName().equals("next")) {
                        if (failNext) {
                            throw failure;
                        }
                        return true;
                    }
                    if (method.getName().equals(
                            "getTimestamp")) {
                        return Timestamp.from(now);
                    }
                    if (method.getName().equals("getLong")) {
                        return 1L;
                    }
                    throw new UnsupportedOperationException(
                            method.getName());
                });
    }

    private static PreparedStatement throwingCloser(
            SQLException failure, ResultSet rows) {
        return (PreparedStatement) Proxy.newProxyInstance(
                loader(),
                new Class<?>[] {PreparedStatement.class},
                (proxy, method, args) -> {
                    if (method.getName().equals("close")) {
                        throw failure;
                    }
                    if (method.getReturnType()
                            .equals(Void.TYPE)) {
                        return null;
                    }
                    if (method.getName().equals(
                            "executeQuery")) {
                        return rows;
                    }
                    throw new UnsupportedOperationException(
                            method.getName());
                });
    }

    private static InvocationHandler failingQuery(
            SQLException failure) {
        return (proxy, method, args) -> {
            if (method.getReturnType().equals(Void.TYPE)) {
                return null;
            }
            if (method.getName().equals("executeQuery")) {
                throw failure;
            }
            throw new UnsupportedOperationException(
                    method.getName());
        };
    }

    private static InvocationHandler returningQuery(
            ResultSet rows) {
        return (proxy, method, args) -> {
            if (method.getReturnType().equals(Void.TYPE)) {
                return null;
            }
            if (method.getName().equals("executeQuery")) {
                return rows;
            }
            throw new UnsupportedOperationException(
                    method.getName());
        };
    }

    private static Connection connectionFor(
            PreparedStatement stmt) {
        return (Connection) Proxy.newProxyInstance(
                loader(), new Class<?>[] {Connection.class},
                (proxy, method, args) -> {
                    if (method.getReturnType()
                            .equals(Void.TYPE)) {
                        return null;
                    }
                    if (method.getName().equals(
                            "prepareStatement")) {
                        return stmt;
                    }
                    throw new UnsupportedOperationException(
                            method.getName());
                });
    }

    private static DataSource singleConnection(
            Connection conn) {
        return (DataSource) Proxy.newProxyInstance(loader(),
                new Class<?>[] {DataSource.class},
                (proxy, method, args) -> conn);
    }

    private static ClassLoader loader() {
        return JdbcLeaseStoreSupport.class.getClassLoader();
    }
}
