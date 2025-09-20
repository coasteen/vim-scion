command! EditPlugins execute 'edit' fnamemodify(globpath(&runtimepath, 'vim-graft/config.rb', 1), ':p')
command! SyncPlugins execute '!ruby ' fnamemodify(globpath(&runtimepath, 'vim-graft/graft.rb', 1), ':p')
