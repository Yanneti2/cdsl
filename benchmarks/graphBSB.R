#!/usr/bin/env Rscript
# Gráfico overhead x tempo de operação das estruturas sucintas (benchmarks bsb).
#
# Cada ponto = uma estrutura numa densidade, com o tamanho n fixo no gráfico.
#   eixo x  -> overhead de espaço (% sobre os n bits do vetor original)
#   eixo y  -> tempo médio por operação (ns)
#   cor     -> estrutura
#   formato -> densidade
# Gera um gráfico para cada tamanho em TAMANHOS.
#
# Uso: Rscript graphBSB.R   (pode rodar de qualquer pasta; os caminhos abaixo
#      são relativos à pasta onde este arquivo está: benchmarks/)
#      Pastas esperadas: RRR/10kresults, bitvectorBS/results,
#                        jacobsonrank/results e bitvector/results
# Requer: ggplot2  (install.packages("ggplot2"))

suppressPackageStartupMessages(library(ggplot2))

# Vai para a pasta do próprio script, para os caminhos relativos funcionarem
# de qualquer lugar.
local({
  arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  if (length(arg) == 1) setwd(dirname(normalizePath(sub("^--file=", "", arg))))
})

# ========================= CONFIGURAÇÃO =========================

OPERACAO    <- "r1"            # "r0" ou "r1"
TAMANHOS    <- c(256, 8192)    # um gráfico por tamanho
PASTA_SAIDA <- "graficos"
ESCALA_LOG_X <- FALSE          # TRUE se os overheads tiverem ordens de grandeza diferentes
ESCALA_LOG_Y <- FALSE          # idem para os tempos
EXCLUIR_DENSIDADES <- c(0.1, 70, 99, 99.9)   # densidades (em %) que ficam fora do gráfico
AFASTAR_PONTOS <- TRUE         # espalha lado a lado os pontos da mesma estrutura
                               # que têm exatamente o mesmo overhead
TOLERANCIA_TAMANHO <- 0.01     # se uma estrutura não tem exatamente o n pedido, usa o
                               # tamanho mais próximo que estiver a até 1% de distância

# Uma entrada por estrutura:
#   nome   -> como aparece na legenda
#   pasta  -> onde estão os CSVs (relativo à pasta deste script)
#   prefixo-> início do nome do arquivo; "{op}" vira OPERACAO.
#             O arquivo deve terminar em "-d<densidade>.csv" (ex.: -d50.csv, -d.1.csv)
#   coluna_memoria -> coluna(s) do CSV com a memória da estrutura (bytes);
#             se forem várias, elas são somadas (ex.: bitvector + estrutura de rank)
#   guarda_bitvector -> TRUE se a estrutura precisa do vetor de bits original
#             além da memória medida (ex.: rank sobre bitvector puro);
#             FALSE se a memória medida já é a estrutura inteira.
ESTRUTURAS <- list(
  list(nome = "RRR",
       pasta = "RRR/10kresults",
       prefixo = "bsb-rrr-new-1-10k-{op}-d",
       coluna_memoria = "RS_Memory",
       guarda_bitvector = FALSE),
  list(nome = "BitvectorBS",
       pasta = "bitvectorBS/results",
       prefixo = "bsb-bitvectorBS-{op}-d",
       coluna_memoria = "BV_Memory",
       guarda_bitvector = FALSE),
  list(nome = "Jacobson",
       pasta = "jacobsonrank/results",
       prefixo = "jacobson-bsb-{op}-d",
       coluna_memoria = c("BV_Memory", "RS_Memory"),   # bitvector + rank
       guarda_bitvector = FALSE),
  list(nome = "Bitvector Naive",
       pasta = "bitvector/results",
       prefixo = "bitvector-bsb-{op}-d",
       coluna_memoria = "BV_Memory",
       guarda_bitvector = FALSE)
)

ler_estrutura <- function(e) {
  prefixo <- gsub("{op}", OPERACAO, e$prefixo, fixed = TRUE)
  if (!dir.exists(e$pasta)) {
    warning(sprintf("Pasta não encontrada para %s: %s (estrutura ignorada)", e$nome, e$pasta))
    return(NULL)
  }
  arquivos <- list.files(e$pasta, full.names = TRUE)
  nomes <- basename(arquivos)
  ok <- startsWith(nomes, prefixo) & grepl("-d[0-9.]+\\.csv$", nomes) &
        !grepl("-", substring(nomes, nchar(prefixo) + 1))   # evita casar prefixos maiores
  arquivos <- arquivos[ok]
  if (length(arquivos) == 0) {
    warning(sprintf("Nenhum CSV com prefixo '%s' em %s", prefixo, e$pasta))
    return(NULL)
  }

  partes <- lapply(arquivos, function(f) {
    df <- read.csv(f, sep = ";", dec = ".", fill = TRUE)
    faltando <- setdiff(c("Size", "Time", e$coluna_memoria), names(df))
    if (length(faltando) > 0)
      stop(sprintf("%s não tem as colunas: %s", f, paste(faltando, collapse = ", ")))
    dens <- as.numeric(sub(".*-d([0-9.]+)\\.csv$", "\\1", basename(f)))
    data.frame(estrutura = e$nome,
               densidade = dens,
               n         = df$Size,
               tempo     = df$Time,
               memoria   = rowSums(df[, e$coluna_memoria, drop = FALSE]),
               guarda_bv = e$guarda_bitvector)
  })
  do.call(rbind, partes)
}

dados <- do.call(rbind, lapply(ESTRUTURAS, ler_estrutura))
if (is.null(dados) || nrow(dados) == 0) stop("Nenhum dado lido. Confira as pastas e prefixos em ESTRUTURAS.")

# Tira as densidades excluídas
dados <- dados[!sapply(dados$densidade, function(x) any(abs(x - EXCLUIR_DENSIDADES) < 1e-9)), ]

# Mediana das repetições de cada (estrutura, densidade, n)
dados <- aggregate(cbind(tempo, memoria) ~ estrutura + densidade + n + guarda_bv,
                   data = dados, FUN = median)

# Overhead = espaço total além dos n bits do vetor original, em % de n.
#   guarda_bitvector = TRUE : total = n + memoria*8  -> overhead = memoria*8 / n
#   guarda_bitvector = FALSE: total = memoria*8      -> overhead = (memoria*8 - n) / n
#     (pode ser negativo: significa que a estrutura comprimiu o vetor)
dados$total_bits <- dados$memoria * 8 + ifelse(dados$guarda_bv, dados$n, 0)
dados$overhead   <- 100 * (dados$total_bits - dados$n) / dados$n

# Rótulos de densidade em ordem numérica (0.1%, 1%, 5%, ...)
niveis <- sort(unique(dados$densidade))
dados$dens_rotulo <- factor(paste0(format(dados$densidade, trim = TRUE, drop0trailing = TRUE), "%"),
                            levels = paste0(format(niveis, trim = TRUE, drop0trailing = TRUE), "%"))

formas <- c(16, 17, 15, 18, 3, 4, 8, 1, 2, 0, 5, 6, 7, 9, 10, 11, 12, 13, 14)
if (length(niveis) > length(formas)) stop("Densidades demais para formatos distintos.")

dir.create(PASTA_SAIDA, showWarnings = FALSE)
operacao_txt <- if (OPERACAO == "r0") "rank0" else "rank1"

for (tam in TAMANHOS) {
  # Para cada estrutura, pega o n pedido ou, se ele não existir nos dados,
  # o tamanho mais próximo dentro da tolerância.
  notas <- character(0)
  d <- do.call(rbind, lapply(split(dados, dados$estrutura), function(de) {
    ns <- sort(unique(de$n))
    melhor <- ns[which.min(abs(ns - tam))]
    if (abs(melhor - tam) / tam > TOLERANCIA_TAMANHO) {
      warning(sprintf("%s não tem n = %d nem tamanho próximo; fica fora do gráfico", de$estrutura[1], tam))
      return(NULL)
    }
    if (melhor != tam)
      notas <<- c(notas, sprintf("%s usa n = %d (n\u00e3o h\u00e1 %d nos dados)", de$estrutura[1], melhor, tam))
    de[de$n == melhor, ]
  }))
  if (is.null(d) || nrow(d) == 0) { warning(sprintf("Nenhum dado com n = %d", tam)); next }

  # Pontos da mesma estrutura com o mesmo overhead ficariam um em cima do outro
  # (só o último apareceria). Afasta esses pontos lateralmente, em ordem de densidade.
  d$x_plot <- d$overhead
  afastou <- FALSE
  if (AFASTAR_PONTOS) {
    passo <- 0.02 * diff(range(d$overhead))
    if (passo == 0) passo <- 1
    chave <- paste(d$estrutura, round(d$overhead, 6))
    k <- ave(seq_len(nrow(d)), chave, FUN = length)
    i <- ave(d$densidade, chave, FUN = rank)
    d$x_plot <- d$overhead + (i - (k + 1) / 2) * passo
    afastou <- any(k > 1)
  }

  g <- ggplot(d, aes(x = x_plot, y = tempo, color = estrutura, shape = dens_rotulo)) +
    geom_point(size = 3.5, stroke = 1.1) +
    scale_shape_manual(values = formas[seq_along(niveis)], name = "Densidade", drop = FALSE) +
    labs(title = sprintf("Overhead x tempo de %s  (n = %d bits)", operacao_txt, tam),
         x = "Overhead de espa\u00e7o (% sobre n bits)",
         y = sprintf("Tempo por %s (ns)", operacao_txt),
         color = "Estrutura",
         caption = {
           txt <- c(notas, if (afastou) "Pontos com o mesmo overhead foram afastados lateralmente para n\u00e3o se sobreporem.")
           if (length(txt) > 0) paste(txt, collapse = "\n") else NULL
         }) +
    theme_minimal(base_size = 13) +
    theme(legend.position = "right")

  if (any(d$overhead < 0)) g <- g + geom_vline(xintercept = 0, linetype = "dashed", color = "grey50")
  if (ESCALA_LOG_X) g <- g + scale_x_log10()
  if (ESCALA_LOG_Y) g <- g + scale_y_log10()

  saida <- file.path(PASTA_SAIDA, sprintf("overhead_tempo_%s_n%d.png", OPERACAO, tam))
  ggsave(saida, g, width = 9, height = 6, dpi = 150, bg = "white")
  cat("Gerado:", saida, "\n")
  print(d[order(d$estrutura, d$densidade), c("estrutura", "densidade", "n", "tempo", "memoria", "overhead")],
        row.names = FALSE)
}
