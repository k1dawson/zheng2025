------------------------------------------------------------------------

editor_options: markdown: wrap: 60 ---

# reproducibility_template

zenodo pre-reg doi: DOI: 10.5281/zenodo.24296540

## This is a reproducibility report of \*\*Vocal repertoire expansion in singing mice by coopting a conserved midbrain circuit node\*\* published in Current Biology by *Zheng et al 2025*.

### HOW TO RUN:

First, run **extract_songs.py** in /scripts.

``` bash
python scripts/extract_songs.py 
```

This is a python script adapted from the authors' original jupyter notebooks processing pipeline (see /original_paper/orig_pipeline). It takes the real data for the synaptic silencing experiment (/original_paper/pag_telc) and outputs a filtered table of song duration information for each mouse x condition (**/data/songs_real.csv**).

Then, run the writeup **writeup.qmd**.

``` bash
quarto render writeup/writeup.qmd
```

It will read in the song duration information from the python script. Everything else happens in R and is visible in the markdown file.

### Explanation of repository:

writeup: Stores the qmd and rendered html of the written reproducibility report. Almost all code needed to reproduce the results should exist within the writeup, and all code should be thoroughly explained.

original_paper: Stores the original publication as well as the original data and pipeline orig_pipeline. See nested readme files for further information. Also, see STAR methods in paper for the authors' data repository and github.

data: stores various csvs of data produced throughout this project. *None except songs_real are actually needed to run the writeup*, they have just collected over time for different purposes.

images: stores various plots from the project. The only relevant image for this report is figure7c.png, which is the original figure shown in the paper. All others should exist within the report.
