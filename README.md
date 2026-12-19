# Accessibility of Cooling Locations and Urban Heat Exposure in Münster

Exploratory analysis for the course *Analysis of Spatio-Temporal Data* (WS 2026/27).
The project examines how publicly accessible cooling locations are distributed in the inner city of Münster, whether they are harder to reach in more heat-exposed residential areas, and where additional cooling locations would be needed most.

**Author:** Lena Long  |  **Date:** December 2026  |  **Language/tools:** R (RStudio)

---

## 1. Research questions

1. How are publicly accessible cooling locations spatially distributed across Münster?
2. Are cooling locations less accessible in areas with high urban heat exposure?
3. Which residential areas show the greatest need for additional cooling locations?

## 2. Summary of results

| Question | Result |
|---|---|
| 1 Distribution | The cooling locations are strongly clustered, with a focus on the old town. A large part of this clustering follows the distribution of residential areas; any concentration beyond that is only weak. |
| 2 Accessibility and heat | Descriptively, the distance to the nearest cooling location increases with the heat burden class (median 154 m in class 1, 379 m in class 5). Once spatial autocorrelation is taken into account, the relationship is not statistically robust (spatial error model: +3.3 m per class, p = 0.09). |
| 3 Need | 259 of 1,352 residential areas (19 %) lie in burden class ≥ 4 and more than 500 m from the nearest cooling location. The hotspot test (Getis-Ord Gi\*) finds contiguous clusters of high need mainly at the edge of the study area (south-west, south-east, north-west, north) and low need in the centre. |

Temporal context: the "Stadt Temperatur" sensor network shows a pronounced heat period in late June 2026 (station daily maxima of roughly 37–38 °C, read off the plot, with very warm nights). TODO: insert exact values from `head(tage)`.

## 3. Data

| Dataset | Use | Source |
|---|---|---|
| Urban Climate Analysis 2025, planning guidance map (GeoPackage, layers `01_Stadtgrenze_Muenster`, `08_Bioklimatische_Belastung`) | City boundary, residential areas (`Nutzung = "Wohnbauflaeche"`), heat burden class (`BiB_test`) | City of Münster, [GovData](https://www.govdata.de/suche/daten/stadtklimaanalyse-2025-der-stadt-munster) |
| "Cooler Stadtplan" (cool city map, WFS) | Cooling locations: `Coole Orte` ("cool places"), museums, churches, administrative buildings, outdoor pools, water playgrounds, drinking fountains, refill stations | City of Münster, [Cooler Stadtplan](https://geo.stadt-muenster.de/coolerstadtplan/), service `blaugruener_stadtplan_serv` |
| Sensor network "Stadt Temperatur" (10-minute values, quality-checked from 28 May 2026) | Temporal context (air temperature at the stations in summer 2026) | City of Münster, Data licence Germany – Attribution – Version 2.0 (DL-DE BY 2.0) |

**Deviation from the originally submitted data plan:** instead of OpenStreetMap and the municipal geoportal, the city boundary and residential areas were taken directly from the Urban Climate Analysis GeoPackage (consistent geometry and classes, no further processing needed). No OSM walking network was used; distances are straight-line distances (see limitations).

**Data in the repository:** the full GeoPackage is 3.2 GB and too large for GitHub (even with Git LFS, whose per-file limit is 2 GB on the free plan). The folder `data/` therefore contains `phk_ausschnitt.gpkg`, an extract with the two layers used (city boundary and bioclimatic burden within the study area). It also contains `kuehl.rds`, a snapshot of the retrieved cooling locations. The full file (`PHK_Muenster_rev00.gpkg`) exists only locally, is listed in `.gitignore`, and is not needed to run the analysis.

## 4. Reproduction

1. Clone the repository and open it in RStudio.
2. Nothing else is required: the script uses `data/phk_ausschnitt.gpkg`. If the full file is present at `data/PHK_Muenster_rev00.gpkg`, it is used instead.
3. Install the packages: `sf`, `dplyr`, `ggplot2`, `spdep`, `spatstat`, `spatialreg`, `readr`, `lubridate`.
4. Run `kuehleOrte_Muenster_AOSD.R` (Ctrl+Alt+R). The cooling locations and the sensor data are retrieved online and cached in `data/` afterwards (`kuehl.rds`, `messnetz_sommer2026.rds`).

The script needs internet access for the queries to the City of Münster services. The query for the cooling locations may fail when the server is busy; simply run it again.

## 5. Methods

**Study area:** rectangle of about 5.5 × 5 km around the inner city (EPSG:25832). A 1 km buffer is used for the cooling locations so that places just outside the rectangle do not distort the distances of edge areas.

**Cooling locations:** eight layers of the Cooler Stadtplan were combined (areas are reduced to a point on the surface). Places less than 25 m apart are treated as duplicates and counted once. The choice of layers is an assumption: toilets and playgrounds are not counted as cooling locations.

**Question 1: point pattern analysis** (`spatstat`)
- Kernel density of the cooling locations (Gaussian kernel, bandwidth from `bw.diggle`), expressed as cooling locations per km².
- L function against complete spatial randomness (CSR), 199 simulations, global envelope.
- Quadrat test (4 × 4, Monte Carlo with 999 simulations).
- Inhomogeneous L function with the density of residential areas as the expectation, to test whether the clustering goes beyond what residential development explains.

**Question 2: accessibility and heat**
- Distance = straight line from the centre point of each residential area to the nearest cooling location.
- Relationship with the burden class: boxplot, table by class, Spearman correlation.
- Spatial autocorrelation: Moran's I (5 nearest neighbours, row-standardised), Lagrange multiplier tests, spatial error model (SEM).

**Question 3: areas of need**
- *Rule:* burden class ≥ 4 and distance > 500 m.
- *Hotspot test:* need index = standardised burden class + standardised distance; clusters of the index are identified with the Getis-Ord Gi\* statistic (neighbourhood: the 5 nearest areas, including the area itself). z > 1.96 = hotspot (high need), z < −1.96 = coldspot (low need), at the 5 % level.

**Temporal context:** measurements with a quality flag set are removed. Values deviating by more than 8 K from the median of all stations at the same time are treated as outliers (an assumption by the author). The hottest days are chosen by the network median.

## 6. Figures and what they show

> Image files are in `figures/`. Check the descriptions marked TODO after the final run.

### Fig. 1: Study area
![Study area](figures/fig01_untersuchungsgebiet.png)

City boundary of Münster with the red rectangle marking the inner-city area that is analysed.

### Fig. 2: Heat burden and cooling locations
![Fig. 2](figures/fig02_belastung_kuehlorte.png)

Coloured areas: bioclimatic burden class (light = low, dark red = high). Points: cooling locations by type. The cooling locations, mainly refill stations and museums, are concentrated in the old town; towards the edge many areas of class 3 to 4 have only isolated cooling locations. TODO: confirm the meaning of class 0 and the direction of the scale from the legend of the Urban Climate Analysis (class 0 occurs mainly for forest, water and open land).

### Fig. 3: Kernel density of cooling locations
![Fig. 3](figures/fig03_kerndichte.png)

Smoothed number of cooling locations per km² (yellow = many). The maximum is just under 40 per km² in the inner city, with a second, weaker concentration further south. The smoothing bandwidth is about 250 m.

### Fig. 4: L function against randomness
![Fig. 4](figures/fig04_l_funktion.png)

The x-axis is the distance r in metres, the y-axis the deviation L(r) − r. Positive values indicate clustering. The black curve leaves the grey random envelope clearly from about 100 m. The small dip near 30 m is an artefact of the 25 m filter against duplicates.

### Fig. 5: Inhomogeneous L function
![Fig. 5](figures/fig05_l_funktion_inhomogen.png)

Like Fig. 4, but with the density of residential areas as the expectation. The curve mostly stays within the envelope and exceeds it only in places: the clustering of cooling locations largely follows residential development. The envelope is probably too narrow because the residential density is treated as fixed.

### Fig. 6: Distance by burden class
![Fig. 6](figures/fig06_boxplot_entfernung.png)

The higher the burden class, the longer the typical way to the nearest cooling location (median 154 m in class 1 to 379 m in class 5). Class 1 contains only 20 areas and is uncertain. The relationship is not robust once spatial dependence is accounted for.

### Fig. 7: Need according to the simple rule
![Fig. 7](figures/fig07_bedarf_regel.png)

Red: residential areas with burden class ≥ 4 and more than 500 m to the nearest cooling location (259 of 1,352).

### Fig. 8: Need clusters (Gi\*)
![Fig. 8](figures/fig08_bedarf_gistar.png)

Red: residential areas that, together with their neighbourhood, have unusually high need (221 areas). Blue: unusually low need (216), mainly in the centre. "Coldspot" here means "low need", not "cool". Grey: no notable pattern (915).

### Fig. 9: Air temperature in the sensor network
![Fig. 9](figures/fig09_messnetz_hitzetag.png)

Air temperature at the stations on the hottest days of summer 2026; the red line marks 30 °C. The stations differ mainly at night. TODO: insert the date and values after the final run.

## 7. Limitations

- **Straight-line distance instead of walking distance:** the distance underestimates the actual walking route (canals, railway lines, detours).
- **Choice of cooling locations:** it is based on the Cooler Stadtplan and own assumptions. 61 of 113 places are refill stations (drinking water, not necessarily cool). Large green spaces and water bodies are not included, so residential areas at the edge with parks nearby appear to have more need than they do.
- **No population data:** every residential area counts equally, regardless of the number of inhabitants.
- **Burden classes:** the column is called `BiB_test`; the direction and meaning of its scale have not been fully verified.
- **Spatial dependence:** neighbouring areas are similar to each other, so simple significance tests are too optimistic. Hence Moran's I and the spatial error model.
- **Multiple tests and edge effects:** with 1,352 individual tests, some hotspots arise by chance. At the edge of the extract, neighbours and cooling locations outside the buffer are missing.
- **Areal units:** results depend on how the area is divided into residential polygons (modifiable areal unit problem).
- **Sensor network:** only 36 stations, so no area-wide temperature map. The 8 K outlier threshold is an assumption.

## 8. Files

```
.
├── README.md
├── kuehleOrte_Muenster_AOSD.R   # complete analysis
├── figures/                     # figures
├── data/                        # phk_ausschnitt.gpkg, kuehl.rds (the 3.2 GB file only locally)
└── .gitignore
```

## 9. Sources and licences

- City of Münster: Urban Climate Analysis 2025 (planning guidance map), via GovData. Check the licence stated by the data provider.
- City of Münster: Cooler Stadtplan (WFS `blaugruener_stadtplan_serv`). Check the licence stated by the data provider.
- City of Münster: sensor network "Stadt Temperatur", Data licence Germany – Attribution – Version 2.0.
