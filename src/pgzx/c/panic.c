#include "postgres.h"
#include "access/xact.h"
#include "fmgr.h"
#include "miscadmin.h"
#include "storage/ipc.h"

/* Keep this state private to the extension, including when other pgzx
 * libraries are loaded with RTLD_GLOBAL. Only the calling backend thread
 * may report an ERROR using this frame. */
static _Thread_local sigjmp_buf *active_frame;
static _Thread_local bool reporting;

__attribute__((visibility("hidden"))) Datum
pgzx_guard_call(PGFunction callback, FunctionCallInfo fcinfo)
{
    sigjmp_buf *previous = active_frame;
    Datum result = 0;

    if (PG_exception_stack == NULL || reporting)
        return callback(fcinfo);

    PG_TRY();
    {
        active_frame = PG_exception_stack;
        result = callback(fcinfo);
    }
    PG_FINALLY();
    {
        reporting = false;
        active_frame = previous;
    }
    PG_END_TRY();
    return result;
}

__attribute__((visibility("hidden"))) void
pgzx_report_panic(void)
{
    /* A nested PG_TRY may swallow ERROR and resume damaged code. Only
     * target the guard installed directly around this function. */
    if (active_frame == NULL || active_frame != PG_exception_stack || reporting ||
        CritSectionCount != 0 || proc_exit_inprogress || !IsTransactionState() ||
        in_error_recursion_trouble())
        return;

    /* Disarm before entering error callbacks. Never expose panic data. */
    reporting = true;
    ereport(ERROR,
            (errcode(ERRCODE_INTERNAL_ERROR),
             errmsg_internal("Zig panic in PostgreSQL extension")));
}
