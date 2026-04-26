version 18.5
capture log close
clear all
set more off
set varabbrev off

/*
Construct the PLD2023 sectoral development accounting numbers used in
sector_development_accounting01/02.tex.

The script can live outside the data folder. It reads data from the
SectorAccounting Dropbox folder and writes compact CSV outputs to
Data/Todd/output.

Outputs:
  table1_pld2023_gaps.csv
  table2_hc_nonagriculture.csv
  table2_mexico_departure_sector.csv
  exchange_rate_pwt71_pld2023_comparison.csv
*/

local sectoraccounting "/Users/akos/Library/CloudStorage/Dropbox/AkosBertRichard/SectorAccounting"
capture confirm file "`sectoraccounting'/Data/pld2023_dataset-wide-aggregates.dta"
if _rc {
	local sectoraccounting "/Users/akos/Dropbox/AkosBertRichard/SectorAccounting"
}
local data "`sectoraccounting'/Data"
local todd "`data'/Todd"
local out "`todd'/output"

capture confirm file "`data'/pld2023_dataset-wide-aggregates.dta"
if _rc {
	di as error "Could not locate the SectorAccounting data folder."
	exit 601
}
capture mkdir "`out'"

*******************************************************************************
* 1. PWT 7.1 aggregate PPP and GDP-per-worker bins
*******************************************************************************

import delimited "`todd'/raw data/crosswalk/iso oldnew.csv", varnames(1) clear
tempfile iso_oldnew pwt71 base table2_bins mexico_lp mexico_wages mexico_sector
save `iso_oldnew'

import delimited "`todd'/raw data/pwt/pwt_71.csv", clear
destring rgdpwok xrat ppp, replace ignore("na")
rename countryisocode iso
drop if iso == "CHN"
merge m:1 iso using `iso_oldnew'
replace iso = iso_replace if !missing(iso_replace)
drop _merge iso_replace

gen rgdpwok_usa = rgdpwok if iso == "USA"
egen rgdpwokusa = max(rgdpwok_usa), by(year)
gen glp_gdp71 = rgdpwokusa / rgdpwok

keep if year == 2005
gen cola71 = ppp / xrat
keep iso year cola71 xrat rgdpwok glp_gdp71 currency_unit
rename iso countrycode
rename xrat xr_pwt71
rename rgdpwok lp_pwt71
save `pwt71'

*******************************************************************************
* 2. PLD2023 labor productivity gaps at PWT 7.1 aggregate PPP
*******************************************************************************

use "`data'/pld2023_dataset-wide-aggregates.dta", clear
keep if year == 2005
merge 1:1 countrycode year using `pwt71'
keep if _merge == 3
drop _merge

rename xr xr_pld2023
gen xr_ratio = xr_pld2023 / xr_pwt71
gen abs_log_xr_diff = abs(ln(xr_ratio))
gen use_pld_xr = abs_log_xr_diff > .001
gen xr_for_ppp = xr_pwt71
replace xr_for_ppp = xr_pld2023 if use_pld_xr

preserve
	keep countrycode country year currency_unit xr_pwt71 xr_pld2023 xr_ratio abs_log_xr_diff use_pld_xr
	sort use_pld_xr countrycode
	export delimited using "`out'/exchange_rate_pwt71_pld2023_comparison.csv", replace
restore

* Use the PWT7.1 price level, expressed in the value-added currency units.
gen ppp71 = cola71 * xr_for_ppp

foreach sec in total agriculture nonagriculture {
	gen lp_`sec'_gdp71 = 1000 * va_`sec' / ppp71 / emp_`sec'
	egen lp_`sec'_usa = max(lp_`sec'_gdp71 * (countrycode == "USA"))
	gen glp_`sec'_gdp71 = lp_`sec'_usa / lp_`sec'_gdp71
}

gen emp_nonagriculture_share = emp_nonagriculture / emp_total
gen emp_agriculture_share = emp_agriculture / emp_total

gen bin_gdp71 = .
replace bin_gdp71 = 1 if 1/glp_gdp71 < 1/16
replace bin_gdp71 = 2 if 1/glp_gdp71 >= 1/16 & 1/glp_gdp71 < 1/8  & glp_gdp71 > 1
replace bin_gdp71 = 3 if 1/glp_gdp71 >= 1/8  & 1/glp_gdp71 < 1/4  & glp_gdp71 > 1
replace bin_gdp71 = 4 if 1/glp_gdp71 >= 1/4  & 1/glp_gdp71 < 1/2  & glp_gdp71 > 1
replace bin_gdp71 = 5 if 1/glp_gdp71 >= 1/2  & 1/glp_gdp71 < 1    & glp_gdp71 > 1
drop if missing(bin_gdp71)

gen wage_gain_hs = .
replace wage_gain_hs = 3.2 if bin_gdp71 == 1
replace wage_gain_hs = 2.8 if bin_gdp71 == 2
replace wage_gain_hs = 1.9 if bin_gdp71 == 3
replace wage_gain_hs = 1.8 if bin_gdp71 == 4
replace wage_gain_hs = 1.2 if bin_gdp71 == 5

gen theta_hs_aggregate = .
replace theta_hs_aggregate = 0.66 if bin_gdp71 == 1
replace theta_hs_aggregate = 0.58 if bin_gdp71 == 2
replace theta_hs_aggregate = 0.63 if bin_gdp71 == 3
replace theta_hs_aggregate = 0.48 if bin_gdp71 == 4
replace theta_hs_aggregate = 0.48 if bin_gdp71 == 5

gen hs_aggregate_gap = .
replace hs_aggregate_gap = 31.8 if bin_gdp71 == 1
replace hs_aggregate_gap = 11.9 if bin_gdp71 == 2
replace hs_aggregate_gap = 5.6  if bin_gdp71 == 3
replace hs_aggregate_gap = 3.0  if bin_gdp71 == 4
replace hs_aggregate_gap = 1.3  if bin_gdp71 == 5

save `base'

preserve
	collapse (count) n = glp_total_gdp71 ///
		(mean) hs_aggregate_gap glp_total_gdp71 glp_agriculture_gdp71 glp_nonagriculture_gdp71, ///
		by(bin_gdp71)
	sort bin_gdp71
	export delimited using "`out'/table1_pld2023_gaps.csv", replace
	list, noobs abbreviate(24)
restore

preserve
	collapse (count) n = glp_nonagriculture_gdp71 ///
		(mean) wage_gain_hs theta_hs_aggregate glp_nonagriculture_gdp71 emp_nonagriculture_share, ///
		by(bin_gdp71)
	gen theta_pld_nonagriculture = 1 - ln(wage_gain_hs) / ln(glp_nonagriculture_gdp71)
	sort bin_gdp71
	save `table2_bins'
	export delimited using "`out'/table2_hc_nonagriculture.csv", replace
	list, noobs abbreviate(24)
restore

*******************************************************************************
* 3. Mexico sector results from MMP/LAMP departure sector
*******************************************************************************

preserve
	keep if countrycode == "MEX"
	keep countrycode glp_agriculture_gdp71 glp_nonagriculture_gdp71 emp_agriculture_share emp_nonagriculture_share
	gen oldagdum = 0
	gen lp_gain = glp_nonagriculture_gdp71
	gen employment_share = emp_nonagriculture_share
	tempfile mexico_nonag
	save `mexico_nonag'

	replace oldagdum = 1
	replace lp_gain = glp_agriculture_gdp71
	replace employment_share = emp_agriculture_share
	keep oldagdum lp_gain employment_share
	append using `mexico_nonag'
	keep oldagdum lp_gain employment_share
	duplicates drop
	save `mexico_lp'
restore

use "`todd'/temp/mmp_lamp.dta", clear
keep if iso == "MEX"

local wt
capture confirm variable weight
if !_rc {
	local wt [aw=weight]
}

collapse (mean) meanpre = oldlogwage meanpost = newlogwage meandiff = diff ///
	(count) num = diff `wt', by(oldagdum)
gen wage_gain = exp(meandiff)
gen pre_wage = exp(meanpre)
gen post_wage = exp(meanpost)
merge 1:1 oldagdum using `mexico_lp', nogen keep(3)

gen sector = "Non-agriculture" if oldagdum == 0
replace sector = "Agriculture" if oldagdum == 1
gen theta_mexico = 1 - ln(wage_gain) / ln(lp_gain)

sort oldagdum
export delimited sector oldagdum num pre_wage post_wage wage_gain lp_gain theta_mexico employment_share ///
	using "`out'/table2_mexico_departure_sector.csv", replace
list sector num wage_gain lp_gain theta_mexico employment_share, noobs abbreviate(24)
