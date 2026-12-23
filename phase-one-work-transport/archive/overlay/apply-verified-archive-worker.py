"""Apply only to the exact verified isolated Preview source, never main."""
import argparse
import pathlib
import shutil

p = argparse.ArgumentParser()
p.add_argument("base", type=pathlib.Path)
p.add_argument("out", type=pathlib.Path)
a = p.parse_args()
HERE = pathlib.Path(__file__).resolve().parents[1]

def emit(name, changes):
    content = (a.base / name).read_text()
    for before, after in changes:
        if content.count(before) != 1:
            raise SystemExit(f"Missing or ambiguous exact anchor: {name}")
        content = content.replace(before, after, 1)
    dest = a.out / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(content)

for leaf in ("exact-approved-work-archive.mjs", "request-exact-benchmark-work-archive.mjs",
             "bind-verified-work-archive-queue.mjs", "bind-approved-work-historical-receipts.mjs"):
    dest = a.out / "src" / leaf
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(HERE / "src" / leaf, dest)

emit("src/reality-isolated-approved-work-batch-queue-v1.js", [
    ("queue,readNotices,publishOriginal}={})", "queue,readNotices,publishOriginal,prepareApprovedArchive}={})"),
    ("typeof publishOriginal!=='function')return null;", "typeof publishOriginal!=='function'||typeof prepareApprovedArchive!=='function')return null;"),
    ("  const list=await readNotices(wake);", """  const a=await prepareApprovedArchive(wake,metadata);
  if(a?.status==='ARCHIVE_WAKE_NOT_ADMITTED')return notAdmitted();
  if(!['ARCHIVE_SIGNED_DISPATCH_PREPARED','ARCHIVE_SIGNED_DISPATCH_ALREADY_PREPARED','ARCHIVE_SIGNED_DISPATCH_RECOVERED'].includes(a?.status)||
   a.execution_authorized!==false||!sha.test(a.archive_receipt_sha256??'')||!sha.test(a.dispatch_receipt_sha256??''))
   throw Error('EXACT_WORK_BATCH_ARCHIVE_DISPATCH_RECEIPT_REQUIRED');
  const list=await readNotices(wake);"""),
])
emit("src/reality-isolated-external-universe-host-v1.js", [
    ("import {bindIsolateWorkTransportProbe}", "import {bindVerifiedWorkArchiveQueue} from './bind-verified-work-archive-queue.mjs';\nimport {bindIsolateWorkTransportProbe}"),
    ("""    approvedWorkBatch=bindIsolatedApprovedWorkBatchQueue({owner:config.owner,preview:env.VERCEL_DEPLOYMENT_ID,queue,
     publishOriginal:employee.publish,readNotices:async wake=>{""",
     """    const prepareApprovedArchive=bindVerifiedWorkArchiveQueue({env,owner:config.owner,db:employeeDb,fetchImpl,now});
    if(prepareApprovedArchive)approvedWorkBatch=bindIsolatedApprovedWorkBatchQueue({owner:config.owner,preview:env.VERCEL_DEPLOYMENT_ID,queue,
     prepareApprovedArchive,publishOriginal:employee.publish,readNotices:async wake=>{"""),
    ("    if(!approvedWorkBatch)throw unavailable();", "    if(env.REALITY_ISOLATE_EXACT_ARCHIVE_HANDOFF==='1'&&!approvedWorkBatch)throw unavailable();"),
])
