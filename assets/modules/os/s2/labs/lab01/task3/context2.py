import multiprocessing as mp
import os, resource, time

def burn(n):
    x = 0
    for i in range(n):
        x = (x + i) & 0xFFFF
    return x

def run(n_procs, iters):
    s0 = resource.getrusage(resource.RUSAGE_SELF)
    c0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    t0 = time.monotonic()

    ps = [mp.Process(target=burn, args=(iters,)) for _ in range(n_procs)]
    for p in ps: p.start()
    for p in ps: p.join()

    dt = time.monotonic() - t0
    s1 = resource.getrusage(resource.RUSAGE_SELF)
    c1 = resource.getrusage(resource.RUSAGE_CHILDREN)

    p_vol = s1.ru_nvcsw - s0.ru_nvcsw
    p_invol = s1.ru_nivcsw - s0.ru_nivcsw
    c_vol = c1.ru_nvcsw - c0.ru_nvcsw
    c_invol = c1.ru_nivcsw - c0.ru_nivcsw

    print(f"procs={n_procs} wall={dt:.3f}s | "
          f"parent(vol={p_vol}, invol={p_invol}) | "
          f"children(vol={c_vol}, invol={c_invol})")

if __name__ == "__main__":
    print("usable CPUs:", len(os.sched_getaffinity(0)))
    print("-" * 65)

    # Part 1: Like-for-like comparison with original threading run (4M total iters)
    print("PART 1: Like-for-like (4M total iterations)")
    t_part1 = time.monotonic()
    run(1, 4_000_000)
    run(4, 1_000_000)
    print(f"Part 1 Total Wall Time: {time.monotonic() - t_part1:.3f}s")
    print("-" * 65)

    # Part 2: Scaled workload (40M total iterations)
    print("PART 2: Scaled workload (40M total iterations)")
    t_part2 = time.monotonic()
    run(1, 40_000_000)
    run(2, 20_000_000)
    run(4, 10_000_000)
    print(f"Part 2 Total Wall Time: {time.monotonic() - t_part2:.3f}s")
