version 18.5
capture log close
clear all
set more off
set varabbrev off

/*
Reconstruct the Mexico row in Hendricks-Schoellman (QJE 2018), Table II,
using the public MMP/LAMP export plus the public auxiliary files in the
Harvard Dataverse bundle. The script can live outside the data folder; it
looks for the SectorAccounting data in Dropbox.

Outputs:
  Data/mexico_public_overall.csv
  Data/mexico_public_sector_wage_gains.csv

Notes:
1. The public MMP/LAMP workbook already contains the MATLAB-generated
   adjusted home and U.S. wages (`lastHomeWageAdjusted`, `lastUsWageAdjusted`),
   but the posted `nis.do` does not reproduce the published Mexico row in
   Table II exactly.
2. The code below therefore separates two tasks:
   a. mirror the public Stata sample-selection logic closely enough to recover
      the final Mexico sample size used in the paper (1,910 observations); and
   b. report sectoral wage gains for that public sample under several common
      aggregations (arithmetic means, geometric means, ratio of means).
3. In the posted `nis.do`, the MP timing block also appears to contain a typo:
   the observation-level branch for cases with `yearLastUsJob < yearLastHomeJob`
   references an undefined variable `logwage`. For sample construction below,
   we use the coherent raw-wage version of that timing step.
*/

local sectoraccounting "/Users/akos/Library/CloudStorage/Dropbox/AkosBertRichard/SectorAccounting"
capture confirm file "`sectoraccounting'/Data/Todd/nis.do"
if _rc {
	local sectoraccounting "/Users/akos/Dropbox/AkosBertRichard/SectorAccounting"
}
local todd "`sectoraccounting'/Data/Todd"
local out "`sectoraccounting'/Data"
capture confirm file "`todd'/nis.do"
if _rc {
	di as error "Could not locate the Todd replication folder. Edit local todd at the top of this file."
	exit 601
}

cd "`todd'"

tempfile iso_oldnew country_iso gdp gdp2005 devaluation cola xrate cpswagefile cpswagefile_agg

*******************************************************************************
* 1. Public auxiliary files needed by the MP reconstruction
*******************************************************************************

* ISO crosswalks
import delimited "./raw data/crosswalk/iso oldnew.csv", varnames(1) clear
save `iso_oldnew'

import delimited "./raw data/crosswalk/country_iso.csv", varnames(nonames) clear
rename v1 code
rename v2 name
rename v3 iso
save `country_iso'

* GDP per worker gaps (PWT 7.1 + former-country add-ons from PWT 5.6)
import delimited "./raw data/pwt/pwt_71.csv", clear
destring rgdpwok xrat ppp, replace ignore("na")
rename countryisocode iso
drop if iso == "CHN"
merge m:1 iso using `iso_oldnew'
replace iso = iso_replace if !missing(iso_replace)
drop _merge iso_replace

gen rgdpwok_usa = rgdpwok if iso == "USA"
egen rgdpwokusa = max(rgdpwok_usa), by(year)
gen gdp = rgdpwokusa / rgdpwok

gen gdp2005_tmp = gdp if year == 2005
replace gdp2005_tmp = gdp if year == 1996 & iso == "BMU"
replace gdp2005_tmp = gdp if year == 2000 & inlist(iso, "DMA", "GRD", "SYC")
egen gdp2005 = max(gdp2005_tmp), by(iso)

keep iso year gdp gdp2005 rgdpwok
rename year incwage_refyear
rename rgdpwok gdp_unnorm

preserve
	keep iso incwage_refyear gdp gdp_unnorm
	save `gdp'
restore

keep if incwage_refyear == 2005
keep iso gdp2005
save `gdp2005'

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename RGDPW rgdpwok
rename Year year

keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR" | Country == "U.S.A."
gen iso = "SUN" if Country == "U.S.S.R."
replace iso = "YUG" if Country == "YUGOSLAVIA"
replace iso = "CSK" if Country == "CZECHOSLOVAKIA"
replace iso = "MMR" if Country == "MYANMAR"
replace iso = "USA" if Country == "U.S.A."

keep iso rgdpwok year
gen rgdpwok_usa = rgdpwok if iso == "USA"
egen rgdpwokusa = max(rgdpwok_usa), by(year)
gen gdp = rgdpwokusa / rgdpwok

gen gdp2005_tmp = gdp if year == 1990 & inlist(iso, "YUG", "CSK")
replace gdp2005_tmp = gdp if year == 1989 & inlist(iso, "MMR", "SUN")
egen gdp2005 = max(gdp2005_tmp), by(iso)

rename year incwage_refyear
rename rgdpwok gdp_unnorm
drop if iso == "USA"

preserve
	keep iso incwage_refyear gdp gdp_unnorm
	append using `gdp'
	save `gdp', replace
restore

keep if inlist(iso, "YUG", "CSK", "MMR", "SUN")
keep iso gdp2005
append using `gdp2005'
duplicates drop iso, force
save `gdp2005', replace

* Currency devaluations
import delimited "./raw data/crosswalk/devaluation.csv", varnames(1) clear
replace flag_devaluation = 0 if missing(flag_devaluation)
drop if missing(currency)
save `devaluation'

* PPP / COLA
import delimited "./raw data/pwt/pwt_71.csv", clear
rename countryisocode iso
drop if iso == "CHN"
merge m:1 iso using `iso_oldnew'
replace iso = iso_replace if !missing(iso_replace)
drop _merge iso_replace
destring xrat ppp, replace ignore("na")
gen cola = ppp / xrat
keep iso year cola
rename year incwage_refyear
save `cola'

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename P cola
replace cola = cola / 100
rename Year incwage_refyear
keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR"
gen iso = "SUN" if Country == "U.S.S.R."
replace iso = "YUG" if Country == "YUGOSLAVIA"
replace iso = "CSK" if Country == "CZECHOSLOVAKIA"
replace iso = "MMR" if Country == "MYANMAR"
keep iso cola incwage_refyear
append using `cola'
save `cola', replace

* Exchange rates
import delimited "./raw data/pwt/pwt_71.csv", clear
rename currency_unit currency_name
replace currency_name = "CFA Franc" if currency_name == "CFA Franc BEAC"
destring xrat, replace ignore("na")
merge m:1 currency_name using `devaluation'
keep currency year xrat
drop if missing(currency) | currency < 0
duplicates drop currency year, force
rename year incwage_refyear
save `xrate'

import delimited "./raw data/pwt/pwt_62.csv", clear
rename countryisocode iso
destring xrat, replace ignore("na")

gen currency = .
keep if iso == "AUT" | iso == "BEL" | iso == "CYP" | iso == "GER" | iso == "ESP" | ///
	iso == "FIN" | iso == "FRA" | iso == "GRC" | iso == "IRL" | iso == "ITA" | ///
	iso == "LUX" | iso == "NLD" | iso == "PRT" | iso == "SVK" | iso == "ZWE" | ///
	iso == "SLV" | iso == "MLT"
replace currency = 4 if iso == "AUT"
replace xrat = xrat * 13.7603 if year >= 1999 & iso == "AUT"
replace currency = 5 if iso == "BEL"
replace xrat = xrat * 40.3388 if year >= 1999 & iso == "BEL"
replace currency = 15 if iso == "CYP"
replace currency = 23 if iso == "GER"
replace xrat = xrat * 1.95583 if year >= 1999 & iso == "GER"
replace currency = 54 if iso == "ESP"
replace xrat = xrat * 166.386 if year >= 1999 & iso == "ESP"
replace currency = 21 if iso == "FIN"
replace xrat = xrat * 5.94573 if year >= 1999 & iso == "FIN"
replace currency = 22 if iso == "FRA"
replace xrat = xrat * 6.55957 if year >= 1999 & iso == "FRA"
replace currency = 25 if iso == "GRC"
replace xrat = xrat * 340.75 if year >= 2001 & iso == "GRC"
replace currency = 32 if iso == "IRL"
replace xrat = xrat * 0.787564 if year >= 1999 & iso == "IRL"
replace currency = 33 if iso == "ITA"
replace xrat = xrat * 1936.27 if year >= 1999 & iso == "ITA"
replace currency = 39 if iso == "LUX"
replace xrat = xrat * 40.3399 if year >= 1999 & iso == "LUX"
replace currency = 18 if iso == "NLD"
replace xrat = xrat * 2.20371 if year >= 1999 & iso == "NLD"
replace currency = 48 if iso == "PRT"
replace xrat = xrat * 200.482 if year >= 1999 & iso == "PRT"
replace currency = 143 if iso == "SVK"
replace currency = 64 if iso == "ZWE"
replace currency = 86 if iso == "SLV"
replace currency = 109 if iso == "MLT"

keep currency xrat year
rename year incwage_refyear
append using `xrate'
save `xrate', replace

import delimited "./raw data/pwt/pwt_61.csv", clear
destring xrat, replace ignore("na")
gen currency = 19
keep currency xrat year
rename year incwage_refyear
append using `xrate'
save `xrate', replace

import excel "./raw data/pwt/pwt_56.xls", sheet("PWT56") firstrow clear
rename XR xrat
rename Year incwage_refyear

keep if Country == "U.S.S.R." | Country == "YUGOSLAVIA" | Country == "CZECHOSLOVAKIA" | Country == "MYANMAR"
gen currency = 50 if Country == "U.S.S.R."
replace currency = 137 if Country == "YUGOSLAVIA"
replace currency = 16 if Country == "CZECHOSLOVAKIA"
replace currency = 76 if Country == "MYANMAR"
drop if currency == 16 & incwage_refyear >= 1980
drop if currency == 50 & incwage_refyear >= 1990

keep currency xrat incwage_refyear
append using `xrate'
save `xrate', replace

import delimited "./raw data/pwt/manual.csv", clear
append using `xrate'
save `xrate', replace

* CPS wage adjustments
import delimited "./raw data/cps/logwage.txt", clear
rename v1 logwage_base
rename v2 exp
rename v3 educcat
rename v4 sex
rename v5 year_temp
save `cpswagefile'

import delimited "./raw data/cps/mean_log_wage_by_year.txt", delimiter(space, collapse) varnames(nonames) rowrange(8) clear
keep v1-v2
rename v1 year_temp
rename v2 meanlogwage
gen norm = meanlogwage if year_temp == 2003
egen norm2 = min(norm)
gen aggwageadj = norm2 - meanlogwage
keep year_temp aggwageadj
save `cpswagefile_agg'

*******************************************************************************
* 2. MMP/LAMP step from nis.do, restricted to public data
*******************************************************************************

import excel "./raw data/mmp_lamp/wage_gain_table.xlsx", sheet("Sheet1") firstrow clear

rename country iso
rename yearLastHomeJob incwage_refyear
rename yearLastUsJob incwage_usyear

drop if iso == "PRI"

gen educcat = 1 if edyrs >= 0 & edyrs <= 8
replace educcat = 2 if edyrs >= 9 & edyrs <= 11
replace educcat = 3 if edyrs == 12
replace educcat = 4 if edyrs >= 13 & edyrs <= 15
replace educcat = 5 if edyrs >= 16

merge m:1 iso using `gdp2005'
keep if _merge == 3
drop _merge
gen loggdp2005 = log(gdp2005)

gen gdpcat = 1 if gdp2005 > 16
replace gdpcat = 2 if gdp2005 <= 16 & gdp2005 > 8
replace gdpcat = 3 if gdp2005 <= 8 & gdp2005 > 4
replace gdpcat = 4 if gdp2005 <= 4 & gdp2005 >= 2
replace gdpcat = 5 if gdp2005 < 2

gen oldagdum = 1 if occGroupLastHomeJob == "Ag"
replace oldagdum = 0 if missing(oldagdum)

merge m:1 iso incwage_refyear using `cola'
keep if _merge == 3
drop _merge

gen currency = 14 if iso == "COL"
replace currency = 83 if iso == "DOM"
replace currency = 65 if iso == "ECU"
replace currency = 26 if iso == "GTM"
replace currency = 96 if iso == "HTI"
replace currency = 42 if iso == "MEX"
replace currency = 114 if iso == "NIC"
replace currency = 46 if iso == "PER"
replace currency = 65 if iso == "PRI"
replace currency = 65 if iso == "SLV"

merge m:1 currency incwage_refyear using `xrate'
keep if _merge == 3
drop _merge

gen first = min(incwage_refyear, incwage_usyear)
gen last  = max(incwage_refyear, incwage_usyear)

gen exp = first - yrborn - edyrs - 6
replace exp = 0 if exp >= -2 & exp < 0
replace exp = . if exp < 0
rename first year_temp
merge m:1 year_temp exp sex educcat using `cpswagefile'
drop if _merge == 2
drop _merge exp
rename year_temp first
rename logwage_base logwage_base_first

gen exp = last - yrborn - edyrs - 6
replace exp = 0 if exp >= -2 & exp < 0
replace exp = . if exp < 0
rename last year_temp
merge m:1 year_temp exp sex educcat using `cpswagefile'
drop if _merge == 2
drop _merge exp
merge m:1 year_temp using `cpswagefile_agg'
drop if _merge == 2
drop _merge
rename year_temp last
rename logwage_base logwage_base_last

gen oldlogwage = .
gen newlogwage = .

replace oldlogwage = log(lastHomeWage / (xrat * cola)) + logwage_base_last - logwage_base_first - aggwageadj if incwage_refyear <= incwage_usyear
replace newlogwage = log(lastUsWage) - aggwageadj if incwage_refyear <= incwage_usyear

replace oldlogwage = log(lastHomeWage / (xrat * cola)) - aggwageadj if incwage_refyear > incwage_usyear
replace newlogwage = log(lastUsWage) + logwage_base_last - logwage_base_first - aggwageadj if incwage_refyear > incwage_usyear

merge m:1 currency using `devaluation'
drop if _merge == 2
drop _merge

gen diff = newlogwage - oldlogwage if !missing(gdp2005) & (flag_devaluation == 0 | incwage_refyear > devaluation_year) & abs(incwage_refyear - incwage_usyear) <= 20 & newlogwage > log(0.01) & newlogwage < log(1000) & oldlogwage > log(0.01) & oldlogwage < log(1000)
drop if missing(diff)

gen weight = 1

*******************************************************************************
* 3. Public Mexico summaries
*******************************************************************************

preserve
	keep if iso == "MEX"

	gen pre_ppp  = lastHomeWage / (xrat * cola)
	gen post_us  = lastUsWage
	gen gain     = post_us / pre_ppp
	gen logpre   = log(pre_ppp)
	gen logpost  = log(post_us)
	gen loggain  = log(gain)

	collapse ///
		(mean) pre_mean = pre_ppp post_mean = post_us gain_mean = gain pre_geo = logpre post_geo = logpost gain_geo = loggain gdpgap = gdp2005 ///
		(count) num = gain ///
		[aw = weight]

	replace pre_geo  = exp(pre_geo)
	replace post_geo = exp(post_geo)
	replace gain_geo = exp(gain_geo)
	gen gain_ratio_of_means = post_mean / pre_mean
	gen sample = "Mexican MP"

	order sample pre_mean post_mean gain_ratio_of_means gain_mean pre_geo post_geo gain_geo gdpgap num
	export delimited using "`out'/mexico_public_overall.csv", replace

	di as text "Mexico public-sample summary"
	list sample pre_mean post_mean gain_ratio_of_means gain_mean pre_geo post_geo gain_geo gdpgap num, noobs abbreviate(20)
restore

*******************************************************************************
* 4. Mexico split by pre-migration agriculture vs non-agriculture
*******************************************************************************

preserve
	keep if iso == "MEX"
	gen pre_ppp  = lastHomeWage / (xrat * cola)
	gen post_us  = lastUsWage
	gen gain     = post_us / pre_ppp
	gen logpre   = log(pre_ppp)
	gen logpost  = log(post_us)
	gen loggain  = log(gain)
	gen sector = "Agriculture" if oldagdum == 1
	replace sector = "Non-agriculture" if oldagdum == 0

	collapse ///
		(mean) pre_mean = pre_ppp post_mean = post_us gain_mean = gain pre_geo = logpre post_geo = logpost gain_geo = loggain gdpgap = gdp2005 ///
		(count) num = gain ///
		[aw = weight], by(sector oldagdum)

	replace pre_geo  = exp(pre_geo)
	replace post_geo = exp(post_geo)
	replace gain_geo = exp(gain_geo)
	gen gain_ratio_of_means = post_mean / pre_mean
	egen total_num = total(num)
	gen sample_share = num / total_num
	drop total_num

	order sector pre_mean post_mean gain_ratio_of_means gain_mean pre_geo post_geo gain_geo gdpgap num sample_share
	sort oldagdum
	export delimited using "`out'/mexico_public_sector_wage_gains.csv", replace

	di as text "Mexico public-sample sector summary"
	list sector pre_mean post_mean gain_ratio_of_means gain_mean pre_geo post_geo gain_geo gdpgap num sample_share, noobs abbreviate(20)
restore
