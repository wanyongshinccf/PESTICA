#!/bin/tcsh

set version   = "0.0";  set rev_dat   = "Jun 3, 2024"
# + tcsh version of Wanyong Shin's PESTICA program
set version   = "1.0"; set rev_dat = "Oct 31, 2024"
# Project to switch matlab to AFNI and python (W.S)
set version   = "2.0"; set rev_dat = "Dec 17, 2024"
# debugging, absolute path of input/output
set version   = "3.0"; set rev_dat = "Sept 18, 2026"
# prefix is an optional. 1D file will be generated.
# -do_clean is not option anymore. 
# deleting the intermediate file is default
# if you like to keep them, use "-keep_all"
# add -pmudcm option
set version   = "4.0"; set rev_dat = "Dec 11, 2026"

#
# ----------------------------------------------------------------

# -------------------- set environment vars -----------------------

setenv AFNI_MESSAGE_COLORIZE     NO         # so all text is simple b/w

# ----------------------- set defaults --------------------------

set this_prog = "run_pestica"
set prefix    = ""
set odir      = ""
set wdir      = "."

# --------------------- pestica-specific inputs --------------------

# all allowed slice acquisition keywords
set epi         = ""        # base 3D+time EPI dataset to use to perform corrections
set epi_mask    = ""        # (opt) mask dset name
set jsonfile    = ""        # json file
set tfile       = ""        # tshiftfile (sec)
set physiofile  = ""        # physio file (pmu) for RETROICOR 
set ica_comp    = 15        # Number of PESTICA components
set batchflag   = 0         # default 
set icaflag     = "MATLAB"  # MATLAB or PYTYON
set retflag     = "MATLAB"  # MATLAB or AFNI
set regflag     = "AFNI"    # MATLAB or AFNI
set phycor      = "PESTICA" # PESTICA or PMU (not quite good naming though...)
set qaflag      = "MATLAB"  # MATLAB or PYTHON

set DO_CLEAN    = 1         # default: deleting the intermediate files ub a working dir

set histfile = log_pestica.txt
set do_echo  = ""

set fullcommand         = "$0"
set PESTICA_DIR         = `dirname $fullcommand`
set MATLAB_AFNI_DIR    	= $PESTICA_DIR/afni_matlab
set MATLAB_PESTICA_DIR  = $PESTICA_DIR/pestica_matlab
set MATLAB_EEGLAB_DIR   = $PESTICA_DIR/eeglab
set PESTICA_VOL_DIR     = $PESTICA_DIR/template


# ------------------- process options, a la rr ----------------------

if ( $#argv == 0 ) goto SHOW_HELP

set ac = 1
while ( $ac <= $#argv )
    # terminal options
    if ( ("$argv[$ac]" == "-h" ) || ("$argv[$ac]" == "-help" )) then
        goto SHOW_HELP
    endif
    if ( "$argv[$ac]" == "-ver" ) then
        goto SHOW_VERSION
    endif

    if ( "$argv[$ac]" == "-echo" ) then
        set echo
        set do_echo = "-echo"

    # --------- required

    else if ( "$argv[$ac]" == "-dset_epi" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        # set epi = "$argv[$ac]"
        set epi = `realpath "$argv[$ac]" --no-symlinks`

    else if ( "$argv[$ac]" == "-prefix" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set prefix = "$argv[$ac]"
        set odir = `dirname $prefix`
        set odir = `realpath $odir`
        set oname = `basename $prefix`

    # --------- required either of tfile or json option
    else if ( "$argv[$ac]" == "-tfile" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set tfile = `realpath "$argv[$ac]"`

    else if ( "$argv[$ac]" == "-json" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set jsonfile = `realpath "$argv[$ac]"`

    # --------- opt
    else if ( "$argv[$ac]" == "-dset_mask" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set epi_mask = `realpath "$argv[$ac]"`

    else if ( "$argv[$ac]" == "-pmu" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set physiofile = "$argv[$ac]"
        set phycor = "PMU"

    else if ( "$argv[$ac]" == "-pmudcm" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set physiodcm = "$argv[$ac]"
        set phycor = "PMUDCM"

    # below, checked that only allowed keyword is used
    else if ( "$argv[$ac]" == "-dset_unsat_epi" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set unsatepi = "$argv[$ac]"

    else if ( "$argv[$ac]" == "-comp" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set ica_comp = "$argv[$ac]"

    else if ( "$argv[$ac]" == "-workdir" ) then
        if ( $ac >= $#argv ) goto FAIL_MISSING_ARG
        @ ac += 1
        set wdir = "$argv[$ac]"

        set tf = `python -c "print('/' in '${wdir}')"`
        if ( "${tf}" == "True" ) then
            echo "** ERROR: '-workdir ..' is a name only, no '/' allowed"
            goto BAD_EXIT
        endif

    else if ( "$argv[$ac]" == "-keep_all" ) then
        set DO_CLEAN     = 0
        
    else if ( "$argv[$ac]" == "-auto" ) then
        set batchflag     = 1
        
    else
        echo ""
        echo "** ERROR: unexpected option #$ac = '$argv[$ac]'"
        echo ""
        goto BAD_EXIT
        
    endif
    @ ac += 1
end

# =======================================================================
# ======================== ** Verify + setup ** =========================

# define SLOMOCO directory
set fullcommand = "$0"
set fullcommandlines = "$argv"
setenv PESTICA_DIR          `dirname "${fullcommand}"`
setenv MATLAB_PESTICA_DIR   $PESTICA_DIR/pestica_matlab
setenv MATLAB_EEG_DIR       $PESTICA_DIR/eeglab
setenv MATLAB_AFNI_DIR      $PESTICA_DIR/afni_matlab
setenv PMUEXTRACTOR_DIR     $PESTICA_DIR/physioextractor
setenv PMUSTYLE_DIR         $PMUEXTRACTOR_DIR/physio_styles

if ( "${prefix}" == "" ) then
    echo "** Warning: Physiologic noise corrected outputme IS NOT generated. " |& tee -a $odir/${histfile}
    set odir = `dirname $epi `
endif

# initialize a log file
echo "" >> $odir/$histfile
echo $fullcommand $fullcommandlines >> $odir/$histfile
date >> $odir/$histfile
echo "" >> $odir/$histfile

# ----- find AFNI 

# find AFNI binaries directory
set adir      = ""
which afni >& /dev/null
if ( ${status} ) then
    echo "** ERROR: Cannot find 'afni'" |& tee -a $odir/${histfile}
    goto BAD_EXIT
else
    set aa   = `which afni`
    set adir = $aa:h
endif

# check output directory, use input one if nothing given
if ( ! -e "${odir}" ) then
    echo "++ Making new output directory: $odir" |& tee -a $odir/${histfile}
    \mkdir -p "${odir}"
endif

# make workdir name, if nec
if ( "${wdir}" == "" ) then
    set tmp_code = `3dnewid -fun11`  # should be essentially unique hash
    set wdir     = __workdir_${this_prog}_${tmp_code}
endif

# simplify path to wdir
set owdir = "${odir}/${wdir}"

# make the working directory
if ( ! -e "${owdir}" ) then
    echo "++ Making working directory: ${owdir}" |& tee -a $odir/${histfile}
    \mkdir -p "${owdir}"
else
    echo "+* WARNING:  Somehow found a premade working directory:" |& tee -a $odir/${histfile}
    echo "      ${owdir}" |& tee -a $odir/${histfile}
endif

# find slice acquisition timing
if ( "${jsonfile}" == "" && "${tfile}" == "" ) then
    echo "** ERROR: slice acquisition timing info should be given with -json or -tfile option" |& tee -a $odir/${histfile}
    goto BAD_EXIT
else
  if ( ! -e "${jsonfile}" && "${jsonfile}" != "" ) then
    echo "** ERROR: Json file does not exist" |& tee -a $odir/${histfile}
    goto BAD_EXIT
  endif
  if ( ! -e "${tfile}" && "${tfile}" != "" ) then
    echo "** ERROR: tshift file does not exist" |& tee -a $odir/${histfile}
    goto BAD_EXIT
  endif
endif

# ----- find required dsets, and any properties

if ( "${epi}" == "" ) then
    echo "** ERROR: need to provide EPI dataset with '-dset_epi ..'" |& tee -a $odir/${histfile}
    goto BAD_EXIT
else
    # verify dset is OK to read
    3dinfo "${epi}"  >& /dev/null
    if ( ${status} ) then
        echo "** ERROR: cannot read/open dset: ${epi}" |& tee -a $odir/${histfile}
        goto BAD_EXIT
    endif

    # must have +orig space for input EPI
    set av_space = `3dinfo -av_space "${epi}" `
    if ( "${av_space}" != "+orig" ) then
        echo "** ERROR: input EPI must have +orig av_space, not: ${av_space}" |& tee -a $odir/${histfile}
        goto BAD_EXIT
    endif

    # copy to wdir
    3dcalc 							\
        -a "${epi}"               	\
        -expr 'a'                 	\
        -prefix "${owdir}/epi_00" 	\
        -overwrite					

    # extra parameter info only
    set epi_vol = `3dinfo -nt "${epi}"`
    set epi_sli = `3dinfo -nk "${epi}"`
    set TRsec   = `3dinfo -tr "${epi}"`
    echo "EPI has $epi_vol volumes, $epi_sli slices with TR = $TRsec"
endif

# ----- make automask, if one is not provided
if ( "${epi_mask}" == "" ) then
    echo "++ No mask provided, will make one" |& tee -a $odir/${histfile}
    # remove skull (PT: could use 3dAutomask)
    3dSkullStrip                            \
        -input  "${owdir}"/epi_00+orig      \
        -prefix "${owdir}/___tmp_mask0" 	\
        -overwrite							

    # binarize
    3dcalc                                      \
        -a      "${owdir}/___tmp_mask0+orig"    \
        -expr   'step(a)'                       \
        -prefix "${owdir}/___tmp_mask1"	        \
        -datum  byte -nscale                    \
        -overwrite						

    # inflate mask; name must match wlab name for user mask, above
    3dcalc \
        -a "${owdir}/___tmp_mask1+orig"				\
        -b a+i -c a-i -d a+j -e a-j -f a+k -g a-k 	\
        -expr 'amongst(1,a,b,c,d,e,f,g)'          	\
        -prefix "${owdir}/epi_base_mask"        	\
        -overwrite									

    # clean a bit
    rm ${owdir}/___tmp*
else
    echo "** Brain mask file is provided. " |& tee -a $odir/${histfile}
    3dcalc -a "${epi_mask}"                 \
           -expr 'step(a)'                  \
           -prefix "${owdir}/epi_base_mask" \
           -nscale                          \
           -overwrite						
endif

# ----- save name to apply
set epi_mask = "${owdir}/epi_base_mask+orig"

# ----- slice timing file info
if ( "$jsonfile" != "" && "$tfile" != "")  then
  echo " ** ERROR:  Both jsonfile and tfile options should not be used." |& tee -a $odir/${histfile}
  goto BAD_EXIT
else if ( "$jsonfile" != "")  then
  echo "++ json is provided for the slice timing acquisition info." |& tee -a $odir/${histfile}
  abids_json_info.py -json $jsonfile -field SliceTiming | sed "s/[][]//g" | sed "s/,//g" | xargs printf "%s\n" > ${owdir}/tshiftfile.1D
else if ( "$tfile" != "")  then
  echo "++ tfile is provided for the slice timing acquisition info." |& tee -a $odir/${histfile}
  cp $tfile ${owdir}/tshiftfile.1D
endif


# if pmu is given with an extension
if ( $phycor == "PMU" ) then
    echo $physiofile $physiofile:r
    if ( -f $physiofile ) then
        set physiofile = $physiofile:r
    endif
    cp ${physiofile}.* ${owdir}/
    set physiofilename = `basename $physiofile`
    set physiofile = ${owdir}/${physiofilename}
else if ( $phycor == "PMUDCM" ) then
    cp ${physiodcm} ${owdir}/
    set physiodcm = `basename $physiodcm`
    set physiodcmr = $physiodcm:r
    set physiodcm = ${owdir}/${physiodcm}
    echo $physiodcm $physiodcmr
endif


# =======================================================================
# =========================== ** Main work ** ===========================

# move to wdir to do work
cd "${owdir}"

# polynomial detrending matrix, will be used for RETROICOR or PESTICA
3dDeconvolve                \
    -polort     A           \
    -input  epi_00+orig     \
    -x1D_stop               \
    -x1D    polort_xmat.1D

# tissue masked brain
3dcalc                          \
    -a      epi_00+orig'[0]'    \
    -b      epi_base_mask+orig  \
    -expr   'a*step(b)'         \
    -prefix epi_00_brain        \
    -overwrite


if ( $phycor == "PMU" ) then
    # RETROICOR starts
    # set physiofile = "../$physiofile"
    echo "Running RETROICOR (PMU) Stage 1: Reading PMU files & generating slicewise 1d files " |& tee -a $odir/${histfile}
    
    # read pmu data and saved it as RetroTS.PMU.slibase.1D
    # will be replaced with a python version.
    matlab -nodesktop -nosplash -r "addpath $MATLAB_PESTICA_DIR; addpath $MATLAB_AFNI_DIR; rw_pmu_siemens('epi_00+orig','$physiofile'); [SN RESP CARD] = run_RetroTS('epi_00+orig','card_raw_pmu.dat','resp_raw_pmu.dat','PMU'); exit;" 
else if ( $phycor == "PMUDCM" ) then
    
    fslpython ${PMUEXTRACTOR_DIR}/physioExtractor.py -v 1 -x -f ${physiodcm} \
        `find "${PMUSTYLE_DIR}" -type f -iname "*.xsl"`
    
    fslpython ${PMUEXTRACTOR_DIR}/read_physioExtracted.py \
        -card Style_PULS_${physiodcmr}.txt \
        -resp Style_RESP_${physiodcmr}.txt \
        -ext  Style_EXT1_${physiodcmr}.txt  \
        -TR ${TRsec} -out pmudcm


    # calc time disprepancy
    set duration_epi = `echo "scale=2; ${epi_vol} * ${TRsec}" | bc`
    set len = `wc -l < pmudcm_ext.txt`
    set duration_pmu = `echo "scale=2; ${len} / 50" | bc`
    set offset_pmu = `echo "scale=2; ${duration_epi} - ${duration_pmu}" | bc`

    # 5 padding 
    foreach tfile ( pmudcm_resp.txt pmudcm_card.txt )
        1dtranspose "${tfile}"'[$]' > __rm1.1D
        1dcat __rm1.1D "${tfile}"'{$}' "${tfile}"'{$}' "${tfile}"'{$}' "${tfile}"'{$}' "${tfile}"'{$}' > __rm2.1D
        1dtranspose __rm2.1D > ${tfile}
    end
    rm -rf __rm*

    # physio_cal.py
    set physiocalpy = `which physio_calc.py`
    fslpython ${physiocalpy} \
        -resp_file pmudcm_resp.txt \
        -freq 50 \
        -dset_nt ${epi_vol} \
        -dset_tr ${TRsec} \
        -dset_nslice ${epi_sli} \
        -dset_slice_times `cat tshiftfile.1D` \
        -prefix myPhysio.resp \
        -start_time ${offset_pmu} \
        -out_dir retroicor \
        -rvt_off

    fslpython ${physiocalpy} \
        -card_file pmudcm_card.txt \
        -freq 50 \
        -dset_nt ${epi_vol} \
        -dset_tr ${TRsec} \
        -dset_nslice ${epi_sli} \
        -dset_slice_times `cat tshiftfile.1D` \
        -prefix myPhysio.card \
        -start_time ${offset_pmu} \
        -out_dir retroicor \
        -rvt_off

    fslpython ${physiocalpy} \
        -resp_file pmudcm_resp.txt \
        -freq 50 \
        -dset_nt ${epi_vol} \
        -dset_tr ${TRsec} \
        -dset_nslice ${epi_sli} \
        -dset_slice_times `cat tshiftfile.1D` \
        -prefix myPhysio \
        -start_time ${offset_pmu} \
        -out_dir retroicor \
        -rvt_off

    fslpython ${physiocalpy} \
        -resp_file pmudcm_resp.txt \
        -card_file pmudcm_card.txt \
        -freq 50 \
        -dset_nt ${epi_vol} \
        -dset_tr ${TRsec} \
        -dset_nslice ${epi_sli} \
        -dset_slice_times `cat tshiftfile.1D` \
        -prefix myPhysio \
        -start_time ${offset_pmu} \
        -out_dir retroicor_rvt

    rm -f RetroTS.$phycor.*slibase.1D
    cp retroicor/myPhysio.card_slibase.1D   RetroTS.PMU.card.slibase.1D
    cp retroicor/myPhysio.resp_slibase.1D   RetroTS.PMU.resp.slibase.1D
    cp retroicor/myPhysio_slibase.1D        RetroTS.PMU.slibase.1D

else
    echo "Preparing PESTICA " |& tee -a $odir/${histfile}

    # detrended output will be used for ICA
    3dREMLfit                       \
        -input  epi_00+orig         \
        -matrix polort_xmat.1D      \
        -mask   epi_base_mask+orig  \
        -Oerrts rm.errts        \
        -overwrite	

    # remove the text from the start, will be used in matlab 
    1dcat polort_xmat.1D > rm.polort_xmat.1D 
    \rm -f polort_xmat.1D

	if ( $icaflag == "MATLAB" ) then
    	echo "Running PESTICA Stage 1: slicewise temporal Infomax ICA" |& tee -a $odir/${histfile}
    	matlab -nodesktop -nosplash -r "addpath $MATLAB_AFNI_DIR; addpath $MATLAB_PESTICA_DIR; addpath $MATLAB_EEGLAB_DIR;disp('Wait, script starting...'); prepare_ICA_decomp_polort(${ica_comp},'rm.errts+orig','epi_base_mask+orig'); disp('Stage 1 Done!'); exit;" 
	
	# Under development, not working yet
  	else if ( $icaflag == "PYTHON" ) then
    	echo " working in progress -> not working now "
        python ajunct_slice_ica.py \
            -epi rm.errts+orig \
            -comp 15 \

    else
        echo "** ERROR: icaflag should be either MATLAB or PYTHON." |& tee -a $odir/${histfile}
        goto BAD_EXIT	

    endif

    # delete the residual time series data
    \rm -f rm.errts+orig.*

	echo "Running PESTICA Stage 2: Coregistration of EPI to MNI space and back-transform of templates, followed by PESTICA estimation" |& tee -a $odir/${histfile}
  	# EPI to MNI
  	3dAllineate 										        \
    	-prefix         epi_00_brain.crg2mni.nii 				\
    	-source         epi_00_brain+orig 						\
    	-base           $PESTICA_VOL_DIR/meanepi_mni.brain.nii  \
    	-1Dmatrix_save  epi_00_brain.coreg.mni.1D 		        \
    	-overwrite										
    		
    cat_matvec epi_00_brain.coreg.mni.1D -I -ONELINE > mni.coreg.1D -overwrite

  	# move PESTICA template mni to EPI space
  	3dAllineate 													        \
  		-prefix         ./resp_pestica5.nii 								\
  		-source         $PESTICA_VOL_DIR/resp_mean_mni_PESTICA5.brain.nii 	\
  		-base           epi_00_brain+orig 									\
  		-1Dmatrix_apply mni.coreg.1D 								        \
  		-overwrite													
  
  	3dAllineate 													        \
  		-prefix         ./card_pestica5.nii 								\
  		-source         $PESTICA_VOL_DIR/card_mean_mni_PESTICA5.brain.nii 	\
  		-base           epi_00_brain+orig 									\
  		-1Dmatrix_apply mni.coreg.1D 								        \
  		-overwrite													

 	# run PESTICA
    echo "Running PESTICA Stage 3: Selection of card/resp sigal components " |& tee -a $odir/$histfile
  	matlab -nodesktop -nosplash -r "addpath $MATLAB_AFNI_DIR; addpath $MATLAB_PESTICA_DIR; [card,resp]=apply_PESTICA(${ica_comp},'epi_00+orig','epi_base_mask+orig'); fp=fopen('card_raw_pestica.dat','w'); fprintf(fp,'%g\n',card); fclose(fp); fp=fopen('resp_raw_pestica.dat','w'); fprintf(fp,'%g\n',resp); fclose(fp); exit;" 
	
  	echo "Running PESTICA Stage 4: Temporal filtering PESTICA estimators, cardiac first, then respiratory" |& tee -a $odir/$histfile
  	matlab -nodesktop -nosplash -r "addpath $MATLAB_PESTICA_DIR; addpath $MATLAB_AFNI_DIR; load('card_raw_pestica.dat'); load('resp_raw_pestica.dat'); card=view_and_correct_estimator(card_raw_pestica,'epi_00+orig','c',$batchflag); resp=view_and_correct_estimator(resp_raw_pestica,'epi_00+orig','r',$batchflag);  fp=fopen('card_pestica.dat','w'); fprintf(fp,'%g\n',card); fclose(fp); fp=fopen('resp_pestica.dat','w'); fprintf(fp,'%g\n',resp); fclose(fp); exit;" 

    echo "Running PESTICA Stage 5: Generaing slicewise 1D files for nuisance regressors " |& tee -a $odir/$histfile
    matlab -nodesktop -nosplash -r "addpath $MATLAB_PESTICA_DIR; addpath $MATLAB_AFNI_DIR; [SN RESP CARD] = run_RetroTS('epi_00+orig','card_raw_pestica.dat','resp_raw_pestica.dat','PESTICA'); exit;" 

endif

# Regression starts
if ( $phycor == "PESTICA") then
    echo "Running PESTICA Stage 6: Regression or removal of the physiologic nuisances "  |& tee -a $odir/${histfile}
else  # PMU
    echo "Running RETROICOR (PMU) Stage 2: Regression or removal of the physiologic nuisances " |& tee -a $odir/${histfile}
endif 

if ( $phycor == "PESTICA" ) then
    set phys1d = RetroTS.$phycor.slibase.1D 
    set card1d = RetroTS.$phycor.card.slibase.1D 
    set resp1d = RetroTS.$phycor.resp.slibase.1D 
else
    set phys1d = RetroTS.PMU.slibase.1D 
    set card1d = RetroTS.PMU.card.slibase.1D 
    set resp1d = RetroTS.PMU.resp.slibase.1D 
endif

# statistical
# 1) polort deternding only - will be compared to full model
echo "++ Regress out with detrending"
run_regout_nuisance.tcsh            \
    -dset_epi   epi_00+orig         \
    -dset_mask  epi_base_mask+orig  \
    -polort     A                   \
    -errts                          \
    -prefix     errts.polort        |& tee -a $odir/${histfile}

# 2) polort + cardiac model - will be compared to full model
echo "++ Regress out with cardiac regressors"
run_regout_nuisance.tcsh            \
    -dset_epi   epi_00+orig         \
    -dset_mask  epi_base_mask+orig  \
    -slireg     $card1d             \
    -polort     A                   \
    -errts                          \
    -prefix     errts.cardonly      |& tee -a $odir/${histfile}

# 3) polort + respiratory model - will be compared to a full model
echo "++ Regress out with respiratory regressors"
run_regout_nuisance.tcsh            \
    -dset_epi   epi_00+orig         \
    -dset_mask  epi_base_mask+orig  \
    -slireg     $resp1d             \
    -polort     A                   \
    -errts                          \
    -prefix     errts.responly      |& tee -a $odir/${histfile}

# 4) full model
echo "++ Regress out with cardiac & respiratory regressors"
run_regout_nuisance.tcsh            \
    -dset_epi   epi_00+orig         \
    -dset_mask  epi_base_mask+orig  \
    -slireg     $phys1d             \
    -polort     A                   \
    -errts                          \
    -prefix     errts.${phycor}     |& tee -a $odir/${histfile}

# inject the tissue contrast back
echo "++ Adding tissue contrast "
3dTstat -mean -prefix rm.mean epi_00+orig -overwrite
3dcalc                                      \
    -a      errts.${phycor}+orig            \
    -b      rm.mean+orig                    \
    -c      epi_base_mask+orig              \
    -expr   '(a+b)*step(c)'                 \
    -prefix epi_00_${phycor}+orig	\
    -overwrite

\rm -f rm.mean+orig.*

# find degree of freedom of each model
echo "++ Calculating the significance of fitting"
set zdim    = `3dinfo -nk epi_00+orig`
set cdims   = `1d_tool.py -infile $card1d        -show_rows_cols -verb 0`
set rdims   = `1d_tool.py -infile $resp1d        -show_rows_cols -verb 0`
set pdims   = `1d_tool.py -infile $phys1d        -show_rows_cols -verb 0`
set ddims   = `1d_tool.py -infile polort_xmat.1D -show_rows_cols -verb 0`

set tdim    = `echo $pdims[1]`
set zregdim = `echo $cdims[2]`
@ nreg_card = $zregdim / $zdim
set zregdim = `echo $rdims[2]`
@ nreg_resp = $zregdim / $zdim
set zregdim = `echo $pdims[2]`
@ nreg_full = $zregdim / $zdim

set npolort = `echo $ddims[2]`

@ dof_full  = $tdim - $npolort - $nreg_full
@ dof_card  = $tdim - $npolort - $nreg_card
@ dof_resp  = $tdim - $npolort - $nreg_resp

echo "F-test is running; $dof_resp $dof_card $dof_card "

3dTstat -sos -prefix rss.polort     errts.polort+orig       -overwrite
3dTstat -sos -prefix rss.cardonly   errts.cardonly+orig     -overwrite
3dTstat -sos -prefix rss.responly   errts.responly+orig     -overwrite
3dTstat -sos -prefix rss.physiocor  errts.${phycor}+orig    -overwrite

# delete the residual but keep errts.$physiocor
\rm -f  errts.polort+orig.*     \
        errts.cardonly+orig.*   \
        errts.responly+orig.*   

        
# 1) F map of respiratory model
echo "++ generating Fmap"
3dcalc                                                  \
    -a      rss.cardonly+orig                           \
    -b      rss.physiocor+orig                          \
    -c      epi_base_mask+orig                          \
    -expr   "(a-b)/b*${dof_full}/${nreg_resp}*step(c)"  \
    -prefix Fval_resp                                   \
    -overwrite

# 2) F map of cardiac model
3dcalc                                                  \
    -a      rss.responly+orig                           \
    -b      rss.physiocor+orig                          \
    -c      epi_base_mask+orig                          \
    -expr   "(a-b)/b*${dof_full}/${nreg_card}*step(c)"  \
    -prefix Fval_card                                   \
    -overwrite

# 3) full model
3dcalc                                                  \
    -a      rss.polort+orig                             \
    -b      rss.physiocor+orig                          \
    -c      epi_base_mask+orig                          \
    -expr   "(a-b)/b*${dof_full}/${nreg_full}*step(c)"  \
    -prefix Fval_full                                   \
    -overwrite

# delete a bucket file since 3dTcat does not have -overwrite option
\rm -f epi_00_${phycor}.bucket+orig.*
3dTcat                                  \
    -prefix epi_00_${phycor}.bucket \
    Fval_full+orig                     \
    Fval_resp+orig                     \
    Fval_card+orig   

\rm -f  Fval_full+orig.* \
        Fval_card+orig.* \
        Fval_resp+orig.* \
        rss.*+orig.*


# stat info embeded
3drefit -fbuc           epi_00_${phycor}.bucket+orig
3drefit -sublabel   0   Full_Fstat epi_00_${phycor}.bucket+orig
3drefit -sublabel   1   Resp_Fstst epi_00_${phycor}.bucket+orig
3drefit -sublabel   2   Card_Fstst epi_00_${phycor}.bucket+orig
3drefit -substatpar 0   fift $nreg_full $dof_full epi_00_${phycor}.bucket+orig
3drefit -substatpar 1   fift $nreg_resp $dof_resp epi_00_${phycor}.bucket+orig
3drefit -substatpar 2   fift $nreg_card $dof_card epi_00_${phycor}.bucket+orig


set iname  = epi_00_${phycor}.bucket
set snamec = Coupling_${phycor}_card
set snamer = Coupling_${phycor}_resp
    
if ( -f $iname+orig.HEAD ) then

    echo "" 
    echo "Running Stage 5: Make QA maps" |& tee -a $odir/$histfile
    echo "" 
    
    # change this if the plots always give a poor view of the slices - slice 20 in AFNI is reasonable for most acquisitions
    set dims = `3dAttribute DATASET_DIMENSIONS epi_00+orig`
    set zdim = ${dims[3]}
    set zpos = `echo "scale=0; $zdim/2" | bc`

    if ( $zdim  > 72 ) then
      set mont = 6
    else if ( $zdim > 50 ) then
      set mont = 5
    else if ( $zdim > 32 ) then
      set mont = 4
    else
      set mont = 3
    endif
      
    set fname = `basename epi_00_brain`
         
    @chauffeur_afni                 \
        -ulay $fname+orig           \
        -olay $iname+orig           \
        -func_range 5              \
        -thr_olay_p2stat 0.01       \
        -thr_olay_pside 2sided      \
        -set_xhairs OFF             \
        -montx $mont -monty $mont   \
        -montgap 2                  \
        -set_subbricks -1 1 1       \
        -prefix __tmp_resp          \
        -no_cor -no_sag             \
        -do_clean 
    \mv __tmp_resp.axi.png $snamer.png
      
    @chauffeur_afni                 \
        -ulay $fname+orig           \
        -olay $iname+orig           \
        -func_range 5              \
        -thr_olay_p2stat 0.01       \
        -thr_olay_pside 2sided      \
        -set_xhairs OFF             \
        -montx $mont -monty $mont   \
        -montgap 2                  \
        -set_subbricks -1 2 2       \
        -prefix __tmp_card          \
        -no_cor -no_sag             \
        -do_clean 
    \mv __tmp_card.axi.png $snamec.png
							
else
    echo SKIP QA $iname+orig.BRIK does not exist. |& tee -a $odir/$histfile
endif


# copy the final result
if ( "${prefix}" == "" ) then
	echo "SKIP: Saving physiologic noise corrected EPI dataset. " |& tee -a $odir/$histfile
	
else
	echo "++ Saving physiologic noise corrected EPI dataset is saved with $prefix " |& tee -a $odir/$histfile
	3dcalc                                          \
    	-a      "${owdir}"/epi_00_${phycor}+orig    \
	    -expr   'a'                                 \
    	-prefix "${odir}/${oname}"                  \
 	    -overwrite 		

	echo "++ However, you might not need a $prefix file but $owdir/RetroTS.*.slibase.1D "   |& tee -a $odir/$histfile								
	echo "++ Physio nuisance regressors are recommended to be removd "                      |& tee -a $odir/$histfile		
	echo "++ with motion nuisance regressors AFTER motion correction "                      |& tee -a $odir/$histfile
	echo "++ Check run_slomoco/volmoco.tcsh in PESTICA/SLOMOCO package "                    |& tee -a $odir/$histfile	
endif

# deleting the original input file
\rm -f 	"${owdir}"/epi_00+orig.* 		    \

if ( $DO_CLEAN == 1 ) then
    echo "++ Removing the large size of temporary files in working dir: '$owdir"        |& tee -a $odir/$histfile
    echo "++ DO NOT DELETE working directory. "                                         |& tee -a $odir/$histfile
    echo "++ Generated physio nuisance regressors are used with motion nuisance. "      |& tee -a $odir/$histfile
    
  	\rm -f 	"${owdir}"/epi_00_${phycor}+orig.* 	\
            "${owdir}"/rss.*+orig.*             \
            "${owdir}"/errts.${phycor}+orig.*
    
endif

echo ""
echo "++ DONE.  View the finished, axialized product:" |& tee -a $odir/$histfile
echo ""

goto GOOD_EXIT

# ========================================================================
# ========================================================================

SHOW_HELP:
cat << EOF
-------------------------------------------------------------------------

PESETICA: physsiologoc noise esitmator using temporal ICA

run_pestica.tcsh [option] 

Required options:
    -dset_epi input     = input data is non-motion corrected 4D EPI images. 
                       DO NOT apply any motion correction on input data.
    -tfile 1Dfile       = 1D file is slice acquisition timing info.
                       For example, 5 slices, 1s of TR, ascending interleaved acquisition
                       [0 0.4 0.8 0.2 0.6]
    or 
    -jsonfile jsonfile  = json file from dicom2nii(x) is given

 
Optional:
    -prefix output      = output filename
    -dset_mask  input	= skull stripped mask or brain tissue image
    -pmu        input   = pmu file name for RETROICOR (NOT PESTICA), e.g. *.ext or *.log  
    -workdir directory  = intermediate output data will be generated in the defined directory.
    -auto               = batch mode. Auto selection of the estimated cardiac and respiratory
                          frequency band filtering.
    -keep_all           = this option will keep the large size of intermediate files in a working directory 

EOF

# ----------------------------------------------------------------------

    goto GOOD_EXIT

SHOW_VERSION:
   echo "version  $version (${rev_dat})"
   goto GOOD_EXIT

FAIL_MISSING_ARG:
    echo "** ERROR: Missing an argument after option flag: '$argv[$ac]'"
    goto BAD_EXIT

BAD_EXIT:
    exit 1

GOOD_EXIT:
    exit 0
