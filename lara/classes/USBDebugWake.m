//
//  USBDebugWake.m
//  lara-f2
//
//  In-process wake helpers for idle daemons whose threads are blocked in
//  kernel waits (the RemoteCall guard AST only fires on return to userspace).
//  These send from lara's own process, so they never touch another RC session.
//

#import <Foundation/Foundation.h>
#import <xpc/xpc.h>
#import <notify.h>

void lara_usdbg_xpc_wake(const char *service) {
    if (!service) return;
    xpc_connection_t conn = xpc_connection_create_mach_service(
        service, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), 0);
    if (!conn) return;
    xpc_connection_set_event_handler(conn, ^(xpc_object_t event) {
        (void)event;
    });
    xpc_connection_resume(conn);
    xpc_object_t msg = xpc_dictionary_create(NULL, NULL, 0);
    if (msg) {
        xpc_connection_send_message(conn, msg);
        xpc_release(msg);
    }
    xpc_release(conn);
}

void lara_usdbg_notify_post(const char *name) {
    if (name) notify_post(name);
}
