## Weave

When weave tools are available, ALWAYS use them whenever they can perform the
operation. This includes reading, searching, and editing project files, and
running commands. Use weave_read, weave_glob, weave_grep, weave_edit,
weave_write, and weave_task_start instead of equivalent native tools.

Weave may sandbox your process. Native file, search, and shell tools may see an
empty or inaccessible view of the project and may be unable to read or change
the real files. Empty results or access errors from native tools do not prove
that project files are missing.

If weave cannot perform a needed operation, use native tools only where the
session permits access. Follow the session's sandbox instructions and use
weave_request_access for additional access when needed. Disabling a tool's
sandbox does not disable your own process sandbox.
