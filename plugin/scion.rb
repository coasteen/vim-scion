command! EditPlugins execute 'edit' fnamemodify(globpath(&runtimepath, 'vim-scion/config.rb', 1), ':p')
command! SyncPlugins execute '!ruby ' fnamemodify(globpath(&runtimepath, 'vim-scion/scion.rb', 1), ':p')
