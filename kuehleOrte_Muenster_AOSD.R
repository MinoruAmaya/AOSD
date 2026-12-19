# Fragestellung

# 1. Wie sind öffentlich zugängliche Kühlorte in Münster räumlich verteilt?
# 2. Sind Kühlorte in Gebieten mit hoher Hitzebelastung schlechter erreichbar?
# 3. Welche Wohngebiete haben den größten Bedarf an zusätzlichen Kühlorten?

# einmalig:
# install.packages(c("sf","dplyr","ggplot2","spdep","spatstat","osmdata",
#                    "dodgr","readr","lubridate"))
library(sf); library(dplyr); library(ggplot2)
library(spdep); library(spatstat); library(spatialreg)
library(readr); library(lubridate)
# Arbeitsverzeichnis festlegen
setwd("C:/Users/longl/OneDrive - Universität Münster/Dokumente/GitHub/AOSD")

crs_ms <- 25832   # ETRS89 / UTM 32N
gpkg   <- "C:/Users/longl/OneDrive - Universität Münster/Dokumente/GitHub/AOSD/data/PHK_Muenster_rev00.gpkg"
dir.create("data", showWarnings = FALSE)

file.exists(gpkg)        # muss TRUE sein
file.size(gpkg)          # soll 3248517120 sein
st_layers(gpkg)          # 8 Layer

out <- "data/phk_ausschnitt.gpkg"
if (file.exists(out)) file.remove(out)
st_write(grenze, out, layer = "01_Stadtgrenze_Muenster", quiet = TRUE)
st_write(bio,    out, layer = "08_Bioklimatische_Belastung", append = TRUE, quiet = TRUE)
file.size(out) / 1e6


# Untersuchungsgebiet
grenze <- st_read(gpkg, layer = "01_Stadtgrenze_Muenster") |> st_transform(crs_ms)

bb  <- st_bbox(c(xmin = 403000, ymin = 5754500, xmax = 408500, ymax = 5759500),
               crs = st_crs(crs_ms))
aoi     <- st_as_sfc(bb)
aoi_buf <- st_buffer(aoi, 1000)          # Puffer gegen Randeffekte
xlim_bb <- unname(c(bb["xmin"], bb["xmax"]))
ylim_bb <- unname(c(bb["ymin"], bb["ymax"]))

## Abbildung vom Untersuchungsgebiet
ggplot() +
  geom_sf(data = grenze, fill = "grey95", colour = "grey30") +
  geom_sf(data = aoi, colour = "red", fill = NA, linewidth = 0.8) +
  annotate("text", x = unname(bb["xmin"]), y = unname(bb["ymin"]) - 1000,
           label = "Untersuchungsgebiet (Innenstadt)", colour = "red",
           hjust = 0, size = 3.5) +
  labs(title = "Stadtgebiet Münster mit Untersuchungsgebiet",
       subtitle = "Rotes Rechteck: Ausschnitt (ca. 5,5 × 5 km) für die Analyse der Kühlorte",
       caption = "Daten: Stadt Münster (Stadtgrenze aus PHK-Geopackage)") +
  theme_minimal()


# Hitze und Wohnflaechenbedarf (phk)
bio <- st_read(gpkg, layer = "08_Bioklimatische_Belastung",
               wkt_filter = st_as_text(aoi)) |>
  st_transform(crs_ms) |> st_make_valid()

wohn <- bio |> filter(Nutzung == "Wohnbauflaeche")
st_agr(wohn) <- "constant"               # unterdrückt die sf-Warnung
wohn$id        <- seq_len(nrow(wohn))
wohn$heat_mean <- wohn$BiB_test   


# Kühlorte (Cooler Stadtplan, WFS der Stadt Münster) 
# Wenn schon geladen: kuehl <- readRDS("data/kuehl.rds") und diesen Block überspringen
base <- "https://geo.stadt-muenster.de/mapserv/blaugruener_stadtplan_serv"
wfs  <- paste0("WFS:", base, "?")

hole <- function(l) {
  x <- tryCatch(st_read(wfs, layer = l, quiet = TRUE), error = function(e) NULL)
  if (is.null(x) || nrow(x) == 0) {
    message("Standard-Einlesen fehlgeschlagen bei ", l, " -> Reparaturversuch")
    u <- paste0(base, "?SERVICE=WFS&VERSION=1.1.0&REQUEST=GetFeature&TYPENAME=",
                URLencode(l))
    f <- tempfile(fileext = ".gml")
    download.file(u, f, mode = "wb", quiet = TRUE)
    txt <- readLines(f, warn = FALSE, encoding = "UTF-8")
    txt <- txt[!grepl("^\\s*<!--", txt)]
    txt <- gsub("[[:cntrl:]]", "", txt)
    txt <- gsub("&(?!(amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)", "&amp;",
                txt, perl = TRUE)
    repeat {   # Leerzeichen in Tag-Namen ersetzen (z. B. <ms:Coole Orte>)
      neu <- gsub("(</?ms:[^<>= ]+) ([^<>=]*>)", "\\1_\\2", txt, perl = TRUE)
      if (identical(neu, txt)) break
      txt <- neu
    }
    f2 <- tempfile(fileext = ".gml")
    writeLines(txt, f2, useBytes = TRUE)
    x <- suppressWarnings(tryCatch(st_read(f2, quiet = TRUE), error = function(e) NULL))
    if (is.null(x) || nrow(x) == 0) {
      message("Auch repariert nicht lesbar: ", l)
      return(NULL)
    }
  }
  if (is.na(st_crs(x))) st_crs(x) <- 25832
  x <- x |> st_transform(crs_ms) |> st_make_valid()
  if (any(st_geometry_type(x) %in% c("POLYGON", "MULTIPOLYGON")))
    x <- st_point_on_surface(x)
  st_sf(typ = sub("^ms:", "", l), geometry = st_geometry(x))
}

layer_kern <- c("ms:Coole Orte", "ms:museen", "ms:kirchen", "ms:Verwaltungsgebäude",
                "ms:freibaeder", "ms:wasserspielplaetze",
                "ms:trinkbrunnen", "ms:refillstationen_open_data")

kuehl_roh <- bind_rows(lapply(layer_kern, hole))
table(kuehl_roh$typ)

## Doppelungen (<25 m) entfernen, Reihenfolge von layer_kern = Priorität
nn    <- st_is_within_distance(kuehl_roh, kuehl_roh, dist = 25)
kuehl <- kuehl_roh[!duplicated(sapply(nn, min)), ] |> st_filter(aoi_buf)
nrow(kuehl_roh); nrow(kuehl)
table(kuehl$typ)
saveRDS(kuehl, "data/kuehl.rds")

kuehl_aoi <- st_filter(kuehl, aoi)       # nur Orte im Untersuchungsgebiet

## Abbildung: Belastungsklassen und Kühlorte
ggplot() +
  geom_sf(data = bio, aes(fill = factor(BiB_test)), colour = NA) +
  geom_sf(data = kuehl_aoi, aes(colour = typ), size = 2) +
  scale_fill_brewer(palette = "YlOrRd", name = "Belastungsklasse\n(BiB_test)") +
  scale_colour_brewer(palette = "Dark2", name = "Kühlort-Typ") +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(title = "Bioklimatische Belastung und Kühlorte in der Innenstadt Münsters",
       caption = "Daten: Stadt Münster, Stadtklimaanalyse 2025 und Cooler Stadtplan") +
  theme_minimal()




# Verteilung der Kühlorte (Punktmusteranalyse)
xy <- st_coordinates(kuehl_aoi)
W  <- owin(xrange = xlim_bb, yrange = ylim_bb)
pp <- unique(ppp(xy[, 1], xy[, 2], window = W))

# Kerndichte pro km²
pp_km <- rescale(pp, 1000, "km")
sig   <- bw.diggle(pp_km); sig            # Bandbreite in km, im Text angeben
dens  <- density(pp_km, sigma = sig)
plot(dens, main = "Kernel-Dichte der Kühlorte (pro km²)",
     xlab = "Ost (km)", ylab = "Nord (km)")
plot(pp_km, add = TRUE, pch = 20, cex = 0.4)

# L-Funktion vs. vollständige räumliche Zufälligkeit (CSR)
# L-Funktion klärt die frage: Wie viele andere Kühlorte liegen im Umkreis r um einen typischen Kühlort, verglichen mit einer zufälligen Verteilung?

set.seed(1)
env <- envelope(pp, Lest, nsim = 199, global = TRUE,
                transform = expression(. - r))
plot(env, main = "L-Funktion: Abweichung vom Zufallsmuster",
     xlab = "Abstand r (m)", ylab = "L(r) − r  (>0: geklumpt, <0: gleichmäßig)",
     legend = FALSE)
legend("topleft", bty = "n",
       legend = c("Beobachtet", "Zufall (CSR)", "Simulationsband"),
       lty = c(1, 2, NA), pch = c(NA, NA, 15), col = c("black", "red", "grey70"))

# Quadrat-Test (Monte-Carlo)
quadrat.test(pp, nx = 4, ny = 4, method = "MonteCarlo", nsim = 999)

# Inhomogene L-Funktion: Erwartung = Dichte der Wohnflächen
cw   <- st_coordinates(st_point_on_surface(wohn))
pp_w <- ppp(cw[, 1], cw[, 2], window = W)  # Warnung "points rejected": Randflächen, harmlos
lam  <- density(pp_w, sigma = 500)
lam  <- lam * (npoints(pp) / integral(lam))

set.seed(1)
env2 <- envelope(pp, Linhom, nsim = 199, lambda = lam,
                 simulate = expression(rpoispp(lam)),
                 transform = expression(. - r))
plot(env2, main = "L-Funktion, inhomogen (Erwartung: Wohndichte)",
     xlab = "Abstand r (m)", ylab = "L(r) − r", legend = FALSE)
legend("topleft", bty = "n",
       legend = c("Beobachtet", "Zufall gemäß Wohndichte", "Simulationsband"),
       lty = c(1, 2, NA), pch = c(NA, NA, 15), col = c("black", "red", "grey70"))









# Erreichbarkeit und Hitze
## Entfernung = Luftlinie vom Mittelpunkt der Wohnfläche zum nächsten Kühlort
cen_w <- st_point_on_surface(wohn)
wohn$dist_min <- apply(st_distance(cen_w, kuehl), 1, min) |> as.numeric()
summary(wohn$dist_min)

ggplot(wohn, aes(factor(heat_mean), dist_min)) +
  geom_boxplot() +
  labs(title = "Entfernung zum nächsten Kühlort nach Belastungsklasse",
       x = "Belastungsklasse (BiB_test)", y = "Luftlinie zum nächsten Kühlort (m)") +
  theme_minimal()

cor.test(wohn$heat_mean, wohn$dist_min, method = "spearman")

wohn |> st_drop_geometry() |>
  group_by(Klasse = heat_mean) |>
  summarise(n = n(),
            Median_m = round(median(dist_min)),
            Mittel_m = round(mean(dist_min)),
            Anteil_ueber_500m = round(mean(dist_min > 500), 2))

## Räumliche Autokorrelation
nb <- knn2nb(knearneigh(cen_w, k = 5))
lw <- nb2listw(nb, style = "W")
moran.test(wohn$heat_mean, lw)
moran.test(wohn$dist_min,  lw)

## Räumliches Fehlermodell
m_ols <- lm(dist_min ~ heat_mean, data = wohn)
lm.RStests(m_ols, lw, test = c("RSerr", "RSlag"))
m_sar <- errorsarlm(dist_min ~ heat_mean, data = wohn, listw = lw)
summary(m_sar)





# Bedarfsgebiete

# Belastungsklassen umkehren
wohn$belastung <- 6 - wohn$BiB_test

## Einfache Regel: hohe Belastung und mehr als 500 m Entfernung
wohn$bedarf_regel <- wohn$belastung >= 4 & wohn$dist_min > 500

table(wohn$bedarf_regel)

## Bedarfsindex aus standardisierter Belastung und Entfernung
wohn$need <- as.numeric(
  scale(wohn$belastung) + scale(wohn$dist_min)
)

## Getis-Ord Gi* mit den fünf nächsten Nachbarn
## einschließlich der betrachteten Wohnfläche selbst
lw_self <- nb2listw(include.self(nb), style = "W")

wohn$gi <- as.numeric(localG(wohn$need, lw_self))

## Karte 1: Hotspots (Gi*)

wohn$hot_lab <- factor(
  case_when(
    wohn$gi >  1.96 ~ "Hoher Bedarf (Hotspot)",
    wohn$gi < -1.96 ~ "Geringer Bedarf (Coldspot)",
    TRUE            ~ "Kein auffälliges Muster"
  ),
  levels = c(
    "Hoher Bedarf (Hotspot)",
    "Kein auffälliges Muster",
    "Geringer Bedarf (Coldspot)"
  )
)

table(wohn$hot_lab)

ggplot() +
  geom_sf(data = wohn, aes(fill = hot_lab), colour = NA) +
  geom_sf(data = kuehl_aoi,
          aes(colour = "Vorhandener Kühlort"), size = 0.9) +
  scale_fill_manual(
    values = c(
      "Hoher Bedarf (Hotspot)" = "firebrick",
      "Kein auffälliges Muster" = "grey85",
      "Geringer Bedarf (Coldspot)" = "steelblue"
    ),
    name = "Bedarf an zusätzlichen\nKühlorten (Gi*)",
    drop = FALSE
  ) +
  scale_colour_manual(
    values = c("Vorhandener Kühlort" = "black"),
    name = NULL
  ) +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(
    title = "Wo fehlen Kühlorte? Bedarfs-Hotspots in der Innenstadt Münsters",
    subtitle = "Rot: Wohnflächen mit einem auffällig hohen Bedarfsindex in ihrer Nachbarschaft",
    caption = paste0(
      "Methode: Getis-Ord Gi* (5 nächste Nachbarn), z > 1,96 bzw. < -1,96 (5-%-Niveau)\n",
      "Bedarfsindex = standardisierte Belastungsklasse + standardisierte Luftlinien-Entfernung\n",
      "Daten: Stadt Münster (Stadtklimaanalyse 2025, Cooler Stadtplan)"
    )
  ) +
  theme_minimal() +
  theme(plot.subtitle = element_text(size = 9))


## Karte 2: einfache Regel (hohe Belastung UND weit vom nächsten Kühlort)

ggplot() +
  geom_sf(data = wohn, aes(fill = bedarf_regel), colour = NA) +
  geom_sf(data = kuehl_aoi,
          aes(colour = "Vorhandener Kühlort"), size = 0.9) +
  scale_fill_manual(
    values = c(
      "FALSE" = "grey85",
      "TRUE" = "firebrick"
    ),
    labels = c(
      "FALSE" = "Kein erhöhter Bedarf",
      "TRUE" = "Hoher Bedarf (hohe bis sehr hohe Belastung\nund > 500 m zum nächsten Kühlort)"
    ),
    name = "Bedarf (einfache Regel)"
  ) +
  scale_colour_manual(
    values = c("Vorhandener Kühlort" = "black"),
    name = NULL
  ) +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(
    title = "Wohnflächen mit hoher Belastung und weitem Weg zum nächsten Kühlort",
    caption = paste0(
      "Entfernung = Luftlinie vom Mittelpunkt der Wohnfläche\n",
      "Daten: Stadt Münster (Stadtklimaanalyse 2025, Cooler Stadtplan)"
    )
  ) +
  theme_minimal()


# Vergleich beider Methoden
table(wohn$hot_lab, wohn$bedarf_regel)

# Wohnflächen mit hohem Bedarf nach beiden Methoden
wohn$prioritaet <- wohn$bedarf_regel & wohn$gi > 1.96

table(wohn$prioritaet)

# Prozentualer Anteil
round(mean(wohn$prioritaet) * 100, 2)




# Zeitliche Ergänzung zum Messnetz "Stadt Temperatur"
# Quelle: Stadt Muenster, Datenlizenz Deutschland
f_mess <- "data/messnetz_sommer2026.rds"

if (file.exists(f_mess)) {
  alle <- readRDS(f_mess)
} else {
  hole_woche <- function(von, bis) {
    u <- paste0("https://geo.stadt-muenster.de/mapserv/wetterstationen_serv?SERVICE=WFS",
                "&VERSION=1.1.0&REQUEST=GetFeature&TYPENAME=wetterstationen_zeitreihe_variabel",
                "&OUTPUTFORMAT=CSV_ZEITREIHE_VARIABEL&time_mode=range",
                "&date_from=", von, "T00:00:00&date_to=", bis, "T00:00:00")
    tryCatch(read_csv(u, show_col_types = FALSE,
                      col_types = cols(.default = col_character())),
             error = function(e) { message("Fehler ", von); NULL })
  }
  wochen <- seq(as.Date("2026-06-01"), as.Date("2026-09-08"), by = "7 days")
  alle <- bind_rows(lapply(seq_len(length(wochen) - 1),
                           function(i) hole_woche(wochen[i], wochen[i + 1]))) |>
    mutate(temperature = as.numeric(temperature),
           zeit = ymd_hms(measurement_timestamp)) |>
    filter(!is.na(temperature), !grepl("1", flag_temperature))
  saveRDS(alle, f_mess)
}

# Ausreißer: Messwerte mit mehr als 8 K Abstand zum Netzmedian (gleicher Zeitpunkt)
# werden entfernt (z. B. Spitze von 49,8 °C am 26.06.). Schwelle ist eine Annahme.
netz <- alle |> group_by(zeit) |> summarise(t_med = median(temperature), .groups = "drop")
alle <- alle |> left_join(netz, by = "zeit") |> filter(abs(temperature - t_med) <= 8)

# Heißeste Tage nach Netzmedian (10-Minuten-Werte -> /6 = Stunden)
tage <- netz |> mutate(tag = as.Date(zeit)) |> group_by(tag) |>
  summarise(tmax_netz = max(t_med), h_ab_30 = round(sum(t_med >= 30) / 6, 1)) |>
  arrange(desc(tmax_netz))
head(tage, 8)

heisser_tag <- tage$tag[1]
ggplot(filter(alle, as.Date(zeit) %in% (heisser_tag + 0:1)),
       aes(zeit, temperature, group = device_id)) +
  geom_line(alpha = 0.3) +
  geom_hline(yintercept = 30, colour = "red", linetype = "dashed") +
  labs(title = paste("Lufttemperatur an den Messstationen ab dem", heisser_tag),
       subtitle = "Rote Linie: 30 °C (Hitzewarnstufe 'rot' laut Messnetz)",
       x = "Zeit", y = "Lufttemperatur (°C)",
       caption = "Daten: Stadt Münster, Stadt Temperatur (DL-DE BY 2.0)") +
  theme_minimal()







# Alle Abbildungen / Figuren werden gespeichert
library(sf); library(dplyr); library(ggplot2); library(spatstat)

dir.create("figures", showWarnings = FALSE)
xlim_bb <- unname(c(bb["xmin"], bb["xmax"]))
ylim_bb <- unname(c(bb["ymin"], bb["ymax"]))


## Untersuchungsgebiet
p1 <- ggplot() +
  geom_sf(data = grenze, fill = "grey95", colour = "grey30") +
  geom_sf(data = aoi, colour = "red", fill = NA, linewidth = 0.8) +
  annotate("text", x = unname(bb["xmin"]), y = unname(bb["ymin"]) - 1000,
           label = "Untersuchungsgebiet (Innenstadt)", colour = "red",
           hjust = 0, size = 3.5) +
  labs(title = "Stadtgebiet Münster mit Untersuchungsgebiet",
       subtitle = "Rotes Rechteck: Ausschnitt (ca. 5,5 × 5 km) für die Analyse der Kühlorte",
       caption = "Daten: Stadt Münster (Stadtgrenze aus PHK-Geopackage)") +
  theme_minimal()
ggsave("figures/fig01_untersuchungsgebiet.png", p1, width = 8, height = 7, dpi = 200, bg = "white")


## Belastung und Kühlorte
p2 <- ggplot() +
  geom_sf(data = bio, aes(fill = factor(BiB_test)), colour = NA) +
  geom_sf(data = kuehl_aoi, aes(colour = typ), size = 2) +
  scale_fill_brewer(palette = "YlOrRd", name = "Belastungsklasse\n(BiB_test)") +
  scale_colour_brewer(palette = "Dark2", name = "Kühlort-Typ") +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(title = "Bioklimatische Belastung und Kühlorte in der Innenstadt Münsters",
       caption = "Daten: Stadt Münster, Stadtklimaanalyse 2025 und Cooler Stadtplan") +
  theme_minimal()
ggsave("figures/fig02_belastung_kuehlorte.png", p2, width = 10, height = 7, dpi = 200, bg = "white")


## Kerndichte
png("figures/fig03_kerndichte.png", width = 1600, height = 1400, res = 200)
plot(dens, main = "Kernel-Dichte der Kühlorte (pro km²)",
     xlab = "Ost (km)", ylab = "Nord (km)")
plot(pp_km, add = TRUE, pch = 20, cex = 0.4)
dev.off()


## L-Funktion gegen Zufall
png("figures/fig04_l_funktion.png", width = 1800, height = 1200, res = 200)
plot(env, main = "L-Funktion: Abweichung vom Zufallsmuster",
     xlab = "Abstand r (m)", ylab = "L(r) − r  (>0: geklumpt, <0: gleichmäßig)",
     legend = FALSE)
legend("topleft", bty = "n",
       legend = c("Beobachtet", "Zufall (CSR)", "Simulationsband"),
       lty = c(1, 2, NA), pch = c(NA, NA, 15), col = c("black", "red", "grey70"))
dev.off()


## L-Funktion inhomogen
png("figures/fig05_l_funktion_inhomogen.png", width = 1800, height = 1200, res = 200)
plot(env2, main = "L-Funktion, inhomogen (Erwartung: Wohndichte)",
     xlab = "Abstand r (m)", ylab = "L(r) − r", legend = FALSE)
legend("topleft", bty = "n",
       legend = c("Beobachtet", "Zufall gemäß Wohndichte", "Simulationsband"),
       lty = c(1, 2, NA), pch = c(NA, NA, 15), col = c("black", "red", "grey70"))
dev.off()


## Boxplot Entfernung nach Belastungsklasse
p6 <- ggplot(wohn, aes(factor(heat_mean), dist_min)) +
  geom_boxplot() +
  labs(title = "Entfernung zum nächsten Kühlort nach Belastungsklasse",
       x = "Belastungsklasse (BiB_test)", y = "Luftlinie zum nächsten Kühlort (m)") +
  theme_minimal()
ggsave("figures/fig06_boxplot_entfernung.png", p6, width = 8, height = 6, dpi = 200, bg = "white")


## Bedarf nach einfacher Regel
p7 <- ggplot() +
  geom_sf(data = wohn, aes(fill = bedarf_regel), colour = NA) +
  geom_sf(data = kuehl_aoi, aes(colour = "Vorhandener Kühlort"), size = 0.9) +
  scale_fill_manual(values = c("FALSE" = "grey85", "TRUE" = "firebrick"),
                    labels = c("FALSE" = "Kein erhöhter Bedarf",
                               "TRUE"  = "Hoher Bedarf (Belastungsklasse ≥ 4\nund > 500 m zum nächsten Kühlort)"),
                    name = "Bedarf (einfache Regel)") +
  scale_colour_manual(values = c("Vorhandener Kühlort" = "black"), name = NULL) +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(title = "Wohnflächen mit hoher Belastung und weitem Weg zum nächsten Kühlort",
       caption = "Entfernung = Luftlinie vom Mittelpunkt der Wohnfläche\nDaten: Stadt Münster (Stadtklimaanalyse 2025, Cooler Stadtplan)") +
  theme_minimal()
ggsave("figures/fig07_bedarf_regel.png", p7, width = 10, height = 7, dpi = 200, bg = "white")


## Bedarfs-Cluster (Gi*)
wohn$hot_lab <- factor(
  case_when(wohn$gi >  1.96 ~ "Hoher Bedarf (Hotspot)",
            wohn$gi < -1.96 ~ "Geringer Bedarf (Coldspot)",
            TRUE            ~ "Kein auffälliges Muster"),
  levels = c("Hoher Bedarf (Hotspot)", "Kein auffälliges Muster",
             "Geringer Bedarf (Coldspot)"))

p8 <- ggplot() +
  geom_sf(data = wohn, aes(fill = hot_lab), colour = NA) +
  geom_sf(data = kuehl_aoi, aes(colour = "Vorhandener Kühlort"), size = 0.9) +
  scale_fill_manual(values = c("Hoher Bedarf (Hotspot)" = "firebrick",
                               "Kein auffälliges Muster" = "grey85",
                               "Geringer Bedarf (Coldspot)" = "steelblue"),
                    name = "Bedarf an zusätzlichen\nKühlorten (Gi*)", drop = FALSE) +
  scale_colour_manual(values = c("Vorhandener Kühlort" = "black"), name = NULL) +
  coord_sf(xlim = xlim_bb, ylim = ylim_bb) +
  labs(title = "Wo fehlen Kühlorte? Bedarfs-Hotspots in der Innenstadt Münsters",
       subtitle = "Rot: Wohnflächen, die samt Nachbarschaft stark hitzebelastet und weit von Kühlorten entfernt sind",
       caption = paste0("Methode: Getis-Ord Gi* (5 nächste Nachbarn), z > 1,96 bzw. < -1,96 (5-%-Niveau)\n",
                        "Bedarfsindex = standardisierte Belastungsklasse + standardisierte Luftlinien-Entfernung\n",
                        "Daten: Stadt Münster (Stadtklimaanalyse 2025, Cooler Stadtplan)")) +
  theme_minimal() +
  theme(plot.subtitle = element_text(size = 9))
ggsave("figures/fig08_bedarf_gistar.png", p8, width = 10, height = 7.5, dpi = 200, bg = "white")



## Messnetz am heißesten Tag 
p9 <- ggplot(filter(alle, as.Date(zeit) %in% (heisser_tag + 0:1)),
             aes(zeit, temperature, group = device_id)) +
  geom_line(alpha = 0.3) +
  geom_hline(yintercept = 30, colour = "red", linetype = "dashed") +
  labs(title = paste("Lufttemperatur an den Messstationen ab dem", heisser_tag),
       subtitle = "Rote Linie: 30 °C (Hitzewarnstufe 'rot' laut Messnetz)",
       x = "Zeit", y = "Lufttemperatur (°C)",
       caption = "Daten: Stadt Münster, Stadt Temperatur (DL-DE BY 2.0)") +
  theme_minimal()
ggsave("figures/fig09_messnetz_hitzetag.png", p9, width = 9, height = 6, dpi = 200, bg = "white")


list.files("figures")   # Kontrolle: sollten 9 Dateien sein

