import os, resource, threading, time

def burn(n):
    x = 0
    for i in range(n):
        x = (x + i) & 0xFFFF
    return x

def run(n_threads, iters):
    u0 = resource.getrusage(resource.RUSAGE_SELF)
    t0 = time.monotonic()
    ts = [threading.Thread(target=burn, args=(iters,)) for _ in range(n_threads)]
    for t in ts: t.start()
    for t in ts: t.join()
    dt = time.monotonic() - t0
    u1 = resource.getrusage(resource.RUSAGE_SELF)
    print(f"threads={n_threads} wall={dt:.3f}s "
          f"vol={u1.ru_nvcsw - u0.ru_nvcsw} invol={u1.ru_nivcsw - u0.ru_nivcsw}")

print("visible CPUs:", os.cpu_count())
run(1, 4_000_000)
run(4, 1_000_000)
