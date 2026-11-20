# Avoid repo2docker's Julia 1.13 zstd/Ubuntu 24.04 mismatch with a dated Julia/IJulia image.
FROM quay.io/jupyter/julia-notebook:2026-10-28

ENV JULIA_NUM_PRECOMPILE_TASKS=2 JULIA_NUM_THREADS="1,0" JULIA_CPU_TARGET=generic
WORKDIR ${HOME}
COPY --chown=${NB_UID}:${NB_GID} Project.toml ./
COPY --chown=${NB_UID}:${NB_GID} src/ ./src/
RUN julia --startup-file=no --project=. -e 'using Pkg; Pkg.instantiate(); Pkg.precompile()' && \
    JULIA_PROJECT="" julia --startup-file=no -e 'using IJulia; installkernel("Phenology", "--project=$(pwd())"; specname = "phenology")'
COPY --chown=${NB_UID}:${NB_GID} examples/ ./examples/
